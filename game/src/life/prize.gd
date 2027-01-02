class_name Prize
extends RefCounted
## Пиратство по приказу. Команда, которая на это согласилась (Plunder), догоняет чужое судно, стреляет ему под нос, а не сдалось -
## идёт борт к борту, бросает кошки и лезет на палубу. Сдавшихся не трогают: сидят у мачты, пока носят груз. Потом судно отпускают
## или забирают себе, а его людей отпускают в шлюпке. Убитых здесь не бывает: побитый бросает нож. Это тот же абордаж, что у встречных
## пиратов (Raid), только наоборот: те же кошки, тот же ход через борт и та же ноша на плече.

const SEE := 330.0  # дальше паруса не гонятся
const NEAR := 90.0  # отсюда чужая команда уже видит, сколько нас
const ALONG := 150.0  # а сдавшееся с такого расстояния само подходит к борту
const HOOK := 8.0  # просвет, с которого достают кошки
const REEL := 0.7  # м/с: быстрее борта канатом не сводят
const SLOW := 1.0  # м/с: быстрее сцепленные суда не идут
const SNAP := 3.0  # м/с: рывок, который рвёт канаты
const STUCK := 60.0  # с: столько тянут без толку, пока просвет не уменьшается
const LONG := 300.0  # с погони: не догнали - отстали
const WORK := 200.0  # с: дольше груз не носят, кто-нибудь да придёт
const THINK := 60.0  # с ждут решения о судне
const LOAD := 24.0  # столько уносит один, кг
const GIVES := 30.0  # с таким здоровьем бросают нож
const MEN := 5  # больше через борт не лезет: толкались бы

var s: Squad
var step := ""  # chase - гонятся, hook - стягивают борта, loot - на чужой палубе, choose - ждут решения, back - уходят к себе
var mark: Mark = null
var crew: Dictionary = {}  # номер записи -> {m, d - ноги на палубе, bag: [что, сколько], beat, dig, rail, over}
var foes: Array[Person] = []
var got: Dictionary = {}
var fight := false  # не сдались: дерутся
var take := false  # судно забирают себе
var _spot := Vector3.ZERO  # где у них груз
var _put := Vector3.ZERO  # куда кладут свои
var _side := 0.0  # с какого нашего борта их судно; 0 - ещё не решили
var _fear := 0.0  # насколько им уже страшно
var _hit := 0.0
var _gun := 4.0
var _t := 0.0
var _beat := 0.0
var _held := 0.0
var _mile := INF  # просвет, с которого меряют, догоняем ли
var _mile_t := 0.0
var _ours := false  # сдавшемуся до нас не дойти: идём к нему сами
var _drive := false  # ветер не наш: налегают все, и судно идёт своим ходом
var _full := false
var _best := INF  # самый малый просвет за эту сцепку
var _idle := 0.0  # сколько он уже не уменьшается
var _jerk := 0.0
var _hold_z := INF  # где вдоль нашего борта закрепили их судно; INF - ещё тянут
var _sails: Dictionary = {}  # паруса чужого судна, какими были до сцепки
var _rope: MeshInstance3D = null


## Кого можно взять: торговец в море (k) или судно в рейсе (t). town - кому это судно дорого: там и спросят.
class Mark extends RefCounted:
	var v: Vehicle
	var k: Skipper = null
	var t: Dictionary = {}
	var town: Dictionary = {}

	func ok() -> bool:
		return is_instance_valid(v) and not v.lost and not v.sunk and (k == null or is_instance_valid(k) and not k.gone) and (t.is_empty() or not t.get("wreck", false) and t in G.folk.harbor.trips)

	func name() -> String:
		return Lang.t("Торговое судно") if k else Lang.t("Судно, %s") % town.get("name", "?")

	## Живые люди на палубе.
	func men() -> Array:
		var all: Array = k.men if k else G.folk.harbor._men.get(t.id, [])
		return all.filter(func(q: Variant) -> bool: return is_instance_valid(q) and not (q as Person).dead and (q as Person).boarding == null and ((q as Person).brain is Skipper.Deckhand or (q as Person).brain is Harbor.Hand and not ((q as Person).brain as Harbor.Hand).landed))

	## Груз без тары: у рейса он в записи, у встречного торговца - такой же, как станет, когда он придёт в порт.
	func wares() -> Dictionary:
		if k:
			return k.wares
		if not t.has("load"):
			t.load = {}
		return t.load

	## Касса капитана. У рейса она деревенская.
	func purse() -> int:
		if k:
			return int(k.village.coins)
		return mini(int(G.folk.villages[t.from].get("coins", 0)) / 3, 15 + int(v._len * 3.0))

	func rob(n: int) -> void:
		var own: Dictionary = k.village if k else G.folk.villages[t.from]
		own.coins = maxi(0, int(own.coins) - n)


func _init(of: Squad) -> void:
	s = of


func on() -> bool:
	return step != ""


# --- кого и можно ли


## Чужие суда вокруг, ближние первыми. Своей деревни, уже обобранные, пустые и боевые - не в счёт.
static func marks(p: Vector3, own: Vehicle = null) -> Array[Mark]:
	var out: Array[Mark] = []
	for k in G.folk.seas.ships:
		if is_instance_valid(k) and not k.gone and k.kind == "trader" and k.raid == null and not k.robbed and k.village.get("nation", "") != "corsair" and is_instance_valid(k.v):
			var m := Mark.new()
			m.v = k.v
			m.k = k
			var to: Dictionary = G.folk.villages.get(k.lane.get("to", ""), {})
			var list: Array = G.folk.around(k.v.global_position, 1, true) if to.is_empty() else [to]
			m.town = list[0] if not list.is_empty() else {}
			out.append(m)
	for t: Dictionary in G.folk.harbor.trips:
		if is_instance_valid(t.get("ship")) and not ["prize", "hired", "lift", "wreck", "robbed"].any(func(w: String) -> bool: return t.get(w, false)) and t.get("leg", "") != "ashore" and G.folk.villages.has(t.from) and t.from != G.folk.elder.village().get("id", ""):
			var m := Mark.new()
			m.v = t.ship
			m.t = t
			m.town = G.folk.villages[t.from]
			if m.v._len >= 4.5:
				out.append(m)
	out = out.filter(func(m: Mark) -> bool: return m.ok() and m.v != own and not m.town.is_empty() and G.flat(m.v.global_position - p).length() < SEE)
	out.sort_custom(func(a: Mark, b: Mark) -> bool: return G.flat(a.v.global_position - p).length() < G.flat(b.v.global_position - p).length())
	return out


## Мирное ли это судно: такое, по которому без уговора не стреляют.
static func peaceful(v: Vehicle) -> bool:
	if not is_instance_valid(v) or v.sunk or v.lost:
		return false
	for k in G.folk.seas.ships:
		if is_instance_valid(k) and k.v == v:
			return k.kind == "trader" and k.village.get("nation", "") != "corsair"
	if not G.folk.villages.has(v.folk) or War.stance(G.folk.elder.village(), G.folk.villages[v.folk]) == "foe":
		return false
	return not G.folk.harbor.trips.any(func(t: Dictionary) -> bool: return is_same(t.get("ship"), v) and t.get("foe", false))


## Кого спросят: вся команда судна, кроме арестантов.
func asked() -> Array:
	return s.mates.filter(func(m: Dictionary) -> bool: return not m.has("held") and not m.get("out", false))


## Почему нельзя. Пусто - можно. Судно общее: вести его на разбой должна хотя бы половина.
func refuse(m: Mark, force := false) -> String:
	if on():
		return Lang.t("Одно судно уже берём")
	if s.loan != "":
		return Lang.t("Судно деревенское: на разбой его не поведём")
	var no := s.deaf("go")
	if no == "" and G.player.deck != s.vessel and G.player.vehicle != s.vessel:
		no = Lang.t("Сначала поднимись на борт")
	if no == "":
		no = s.unready()
	if no == "" and s.court.mutiny.balk("raid") != "":
		no = s.court.mutiny.balk("raid")
	if no != "":
		return no
	if m == null or not m.ok():
		return Lang.t("Судна уже не видно")
	if _quay(m):
		return Lang.t("Оно у причала, на глазах у всей деревни. Подождём, пока выйдет")
	var p := s.plunder.poll(asked(), m.town, "sea")
	if not force and (p.go.size() < Plunder.NEED or p.go.size() < p.stay.size()):
		return s.plunder.brief(p)
	if force and p.go.size() + p.stay.filter(func(q: Array) -> bool: return q[1] != "home").size() < Plunder.NEED:
		return Lang.t("Идти некому: нужно хотя бы двое")
	return ""


## У причала стоит, а не на рейде и не в пути.
static func _quay(m: Mark) -> bool:
	if m.t.is_empty() or not m.t.leg in ["load", "stay", "dock", "cast", "wait", "spoil"]:
		return false
	for id: String in [m.t.from, m.t.to]:
		var b: Dictionary = G.folk.villages.get(id, {})
		if b.get("shore") != null and G.flat(b.p).distance_to(G.flat(m.v.global_position)) < 200.0 and not Harbor.off_shore(b, m.v):
			return true
	return false


# --- приказ


## В погоню. Возвращает [вышло ли, ответ команды].
func order(m: Mark, force := false) -> Array:
	var no := refuse(m, force)
	if no != "":
		return [false, no]
	var p := s.plunder.poll(asked(), m.town, "sea")
	var go: Array = p.go
	var stay: Array = p.stay.filter(func(q: Array) -> bool: return not force or q[1] == "home").map(func(q: Array) -> Dictionary: return q[0])
	var forced: Array = p.stay.filter(func(q: Array) -> bool: return force and q[1] != "home").map(func(q: Array) -> Dictionary: return q[0])
	crew.clear()
	var can := (go + forced).filter(func(o: Dictionary) -> bool: return o.role != "helm" and not o.get("weak", false))
	can.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.role == "guard" and b.role != "guard")
	for o: Dictionary in can.slice(0, MEN):
		crew[Plunder._key(o)] = {"m": o, "d": Skipper.Deckhand.new(), "bag": [], "beat": 0.0, "dig": 0.0, "rail": Vector3.INF, "over": false, "home": true}
	if crew.size() < Plunder.NEED:
		crew.clear()
		return [false, Lang.t("На абордаж некому: нужно хотя бы двое, не считая рулевого")]
	if War.stance(G.folk.elder.village(), m.town) != "foe":
		s.plunder.called(go, stay, forced)
	G.folk.elder.voyage.ordered(s, "course")
	mark = m
	m.v.set_meta("prey", true)  # рулевой от него не отворачивает, см. Flotilla.clear
	step = "chase"
	got = {}
	fight = false
	take = false
	_full = false
	_fear = 0.0
	_hit = m.v.struck
	_gun = 3.0
	_t = 0.0
	_beat = 0.0
	_held = 0.0
	_mile = INF
	_mile_t = 0.0
	_ours = false
	_drive = false
	_close = 0.0
	_side = 0.0
	_sails = {}
	if G.folk.seas.long:
		G.folk.seas.slow(Lang.t("Идём обычным ходом"))
	if s.vessel.moored:
		Weigh.order(s.vessel, true)
	s.go = true
	s.canvas = 1.0
	if not s.vessel.battery.guns.is_empty():
		s.vessel.battery.order("open")
	G.snd.at("whistle", s.vessel.global_position, 0.0)
	var word := Lang.t("В погоню! На абордаж пойдут %d") % crew.size()
	return [true, word + ("" if stay.is_empty() else ". " + Lang.t("Против: %s, эти останутся на своём судне") % Foray.names(stay))]


func note() -> String:
	if not on() or not is_instance_valid(mark.v) or not is_instance_valid(s.vessel):
		return ""
	match step:
		"chase":
			return Lang.t("Идём за чужим судном: до него %d м") % roundi(G.flat(mark.v.global_position - s.vessel.global_position).length())
		"hook":
			return Lang.t("Бросили кошки, подтягиваем борт к борту")
		"loot":
			return Lang.t("Дерутся на чужой палубе") if fight else Lang.t("Чужая команда сдалась, переносим груз")
		"choose":
			return Lang.t("Груз у нас. Что делать с судном?")
	return Lang.t("Наши возвращаются на борт")


## Отозвать: погоню бросают, а с чужой палубы сперва уходят к себе.
func recall() -> void:
	if step == "chase":
		_drop(Lang.t("Отставить погоню"))
	elif on() and step != "back":
		_back()


## Старший приказал судну другое: погоня кончена.
func ordered(what: String) -> void:
	if step == "chase" and what in ["stop", "moor", "roads", "shore", "dock", "course", "left", "right", "hold", "go", "slow"]:
		_drop("")


## Решение о судне: отпустить или забрать себе.
func decide(keep: bool) -> void:
	if step != "choose":
		return
	take = keep
	if keep:
		G.say(Lang.t("Судно забираем. Их людей - в шлюпку, пусть гребут к берегу"), "ok")
	_back()


## Кнопки ответа, пока ждут решения: зовёт Harbor.hail.
static func hail(a: Acts) -> void:
	for c in G.folk.fleet.crews():
		var p := c.plunder.prize
		if p.step == "choose":
			a.list.append(Acts.act(Lang.t("Отпустить судно"), "@up", "", 0.0, p.decide.bind(false)))
			a.list.append(Acts.act(Lang.t("Забрать судно себе"), "helm", "", 0.0, p.decide.bind(true)))
			return


# --- каждый кадр


func tick(dt: float) -> void:
	if step == "":
		return
	var v := s.vessel
	if not is_instance_valid(v) or v.lost or v.sunk or v.docked or not s.court.mutiny.riot.is_empty() or s.breaker.on() or s.ashore:
		_drop("")
		return
	if not mark.ok():
		_drop(Lang.t("Судна больше нет"))
		return
	if G.player.dead or G.flat(G.player.global_position - v.global_position).length() > SEE:
		recall()
	_t += dt
	_beat -= dt
	if step == "chase":
		if _beat < 0.0:
			_beat = 0.4
			_chase(0.4)
			if step != "chase":
				return
		if _caught() and gap() < ALONG:
			_furl(mark.v, dt)
			_guide(2.2, dt)
			if _ours:
				_press()
			else:
				s.vessel.led = false
		elif _drive:
			_press()
		return
	_pull(dt)
	if _snapped(dt):
		_drop(Lang.t("Канаты лопнули, не удержали"))
		return
	match step:
		"hook":
			_held = _held + dt if gap() < Raid.GAP and absf(_askew()) < 0.35 else 0.0
			if _held > 1.2:
				_cross()
		"loot":
			if fight:
				_brawl()
			elif _beat < 0.0:
				_beat = 0.5
				if _t > WORK or _full or _next().is_empty() and crew.values().all(func(j: Dictionary) -> bool: return (j.bag as Array).is_empty()):
					step = "choose"
					_t = 0.0
					G.say(Lang.t("Груз у нас: %s. Судно отпустить или забрать себе?") % Court.list_of(got) if not got.is_empty() else Lang.t("Трюм пуст, взять нечего. Судно отпустить или забрать себе?"), "ok")
		"choose":
			if _t > THINK:
				G.say(Lang.t("Молчание - знак согласия: судно отпускаем"))
				decide(false)
		"back":
			if crew.values().all(func(j: Dictionary) -> bool: return _home(j)) or _t > 40.0:
				_finish()


## Просвет между бортами.
func gap() -> float:
	var o := s.vessel.global_transform.affine_inverse() * mark.v.global_position
	return maxf(0.0, absf(o.x) - (s.vessel._wide + mark.v._wide) * 0.5) + maxf(0.0, absf(o.z) - (s.vessel._len + mark.v._len) * 0.35)


# --- погоня


## Встать бортом к его борту: курс держит рулевой, а сюда - куда.
func _chase(dt: float) -> void:
	var v := s.vessel
	var o := mark.v
	var p := v.global_position
	var q := o.global_position
	var far := G.flat(q - p).length()
	var space := gap()
	_mile_t += dt
	if _caught() and _mile != INF:
		if _mile_t > 30.0:
			# Сдались, а сойтись не выходит: село на мель или не пускает ветер. Идём к нему сами, а не вышло и это - бросаем.
			if space > _mile - 5.0:
				if _ours:
					_drop(Lang.t("Мелко здесь: бортами не сойтись. Отпускаем"))
					return
				_ours = true
			_mile = space
			_mile_t = 0.0
	elif _mile_t > 25.0 or _mile == INF:
		# Четверть сотни метров за полминуты не взяли - ветер не в нашу сторону. Ждать у моря погоды незачем.
		if _mile != INF and space > _mile - 25.0 and not _drive and space > HOOK and G.player.vehicle != v:
			_drive = true
			G.say(Lang.t("Ветер не наш, но не отстанем: все к снастям!"))
		_mile = space
		_mile_t = 0.0
	if _t > LONG or far > SEE * 1.5:
		_drop(Lang.t("Не догнать: ушёл. Отстаём"))
		return
	_scare(dt, far)
	var fw := (-o.global_basis.z * Vector3(1, 0, 1)).normalized()
	var me := (-v.global_basis.z * Vector3(1, 0, 1)).normalized()
	if fw.dot(me) < 0.0 and o.linear_velocity.length() < 0.8:
		fw = -fw  # стоит: подходят, как удобнее
	var across := fw.cross(Vector3.UP)
	var e := 1.0 if (p - q).dot(across) >= 0.0 else -1.0
	var ours := v.linear_velocity.length()
	var theirs: Vector3 = o.linear_velocity * Vector3(1, 0, 1) if not o.freeze else fw * 2.6
	var spot := q + across * e * ((v._wide + o._wide) * 0.5 + 5.0) + theirs * clampf(far / maxf(1.5, ours), 0.0, 22.0) * 0.6
	var d := ((spot - p) * Vector3(1, 0, 1))
	var way := d.normalized()
	if space < 26.0:
		way = (fw + d * 0.07).normalized()  # рядом - параллельным курсом, понемногу сближаясь
	if not s.go:
		s.go = true
	s.course = atan2(-way.x, -way.z)
	s.canvas = 1.0 if space > 60.0 else 0.6 if ours < theirs.length() + 1.2 else 0.3
	if _caught():
		s.go = _ours or space > ALONG  # легли в дрейф: сдавшийся сам подходит к борту
	_way = d * 0.3 if space >= 26.0 else theirs + d.limit_length(1.2)
	_close = _close + dt if space < 16.0 else 0.0
	# Сдавшееся ждут борт к борту. А кто удирает, тому бросают и подальше, если рядом идут уже давно.
	if _abeam() and space < HOOK or not _caught() and space < HOOK + minf(6.0, _close * 0.3):
		_grapple()
		return
	if mark.k:
		# Торговец уходит под всеми парусами, но рук у него мало: быстрее нас не идёт.
		mark.k.chased = Vector3.ZERO if _caught() else ((q - p) * Vector3(1, 0, 1)).normalized() * 0.7 + Vehicle.wind_dir()  # под ветер: против него не уйти и ему
		mark.k.pace = clampf(ours * 0.62, 1.2, 3.2)


var _way := Vector3.ZERO  # куда и как быстро нам сейчас, м/с
var _close := 0.0  # сколько уже идём рядом


## Ветер не наш: судно ведут так же, как держат строй, см. Flotilla._keep.
func _press() -> void:
	var v := s.vessel
	if G.player.vehicle == v:
		v.led = false
		return  # у штурвала игрок: догоняет сам
	v.led = true
	var vd := Flotilla._deep(v, _way.limit_length(3.4))
	var fw := (-v.global_basis.z * Vector3(1, 0, 1)).normalized()
	var turn := clampf(fw.signed_angle_to(vd.normalized(), Vector3.UP), -1.0, 1.0) if vd.length() > 0.3 else 0.0
	v.lead(fw * vd.length() * (1.0 - 0.6 * absf(turn)), 0.8, turn * 0.36, 1.6)


func _caught() -> bool:
	return _fear >= 1.0


## Сдадутся ли: боятся числа, выстрелов и того, что мы всё ближе. Упрямых один из пяти.
func _scare(dt: float, far: float) -> void:
	if _caught() or far > NEAR:
		return
	var men := maxi(1, mark.men().size())
	var nerve := 0.5 + float(absi(hash([mark.town.get("id", ""), int(mark.v._len * 10.0), "nerve"])) % 100) * 0.012  # 0.5 - робкие, 1.7 - упрямые
	_fear += dt * 0.03 * clampf(float(crew.size()) / men, 0.5, 2.0) * (1.6 if far < 45.0 else 1.0) / nerve
	if mark.v.struck > _hit:
		_hit = mark.v.struck
		_fear += 0.4 / nerve
	_gun -= dt
	if _gun < 0.0 and far > 24.0:
		_gun = 9.0
		if _warn():
			_fear += 0.45 / nerve
	if _caught():
		_mile = gap()
		_mile_t = 0.0
		mark.v.set_meta("grab", true)
		G.folk.dockside.wake(mark.v)
		mark.v.moored = false
		if mark.k:
			mark.k.chased = Vector3.ZERO
			mark.k.held = true
		G.snd.at("whistle", mark.v.global_position, 2.0)
		G.say(Lang.t("Убирают паруса: сдаются! Велим подойти к борту"), "ok")


## Выстрел под нос: ядро ложится в воду перед судном, а не в людей. Пушек или пушкаря нет - и выстрела нет.
func _warn() -> bool:
	var v := s.vessel
	if v.battery.guns.is_empty() or not s.mates.any(func(m: Dictionary) -> bool: return m.role == "gun" or s.alert == "guns"):
		return false
	var o := mark.v
	var at := o.global_position - o.global_basis.z * (o._len * 0.5 + 16.0) + o.linear_velocity * 2.0
	at.y = G.water.level(at) if G.water.level(at) > -900.0 else o.global_position.y
	# Одна пушка, и не залпом по всей длине борта: остальные молчат.
	var B := v.battery
	for g: Build.Piece in B.guns:
		var q := B.slot_of(g)
		if not g.data.get("load", false) or not q.is_empty() and not B.ready(q) or (-(v.global_transform * g.xf).basis.z).dot((at - v.global_position).normalized()) < 0.2 or absf(B.lay.beyond(g, at)) > 0.10 or B.lay.ours(g, at) != null:
			continue
		B.hot = true
		B.facing = signf((v.global_transform.affine_inverse() * at).x)
		if not q.is_empty():
			q.fire = true
		B.lay.point(g, {"at": at, "foe": null, "far": at.distance_to(v.global_position), "sky": false}, true, 0.05, Vector3.ZERO)
		G.say(Lang.t("Выстрел под нос: пусть ложатся в дрейф"))
		return true
	return false


## Насколько их судно стоит наискось к нашему борту. Носом в корму - тоже вдоль борта.
func _askew() -> float:
	var fw := (-s.vessel.global_basis.z * Vector3(1, 0, 1)).normalized()
	var me := (-mark.v.global_basis.z * Vector3(1, 0, 1)).normalized()
	return me.signed_angle_to(fw if me.dot(fw) >= 0.0 else -fw, Vector3.UP)


## Стоит ли оно уже борт к борту, а не перед нашим носом и не за кормой.
func _abeam() -> bool:
	var o := s.vessel.global_transform.affine_inverse() * mark.v.global_position
	return absf(o.x) >= (s.vessel._wide + mark.v._wide) * 0.5 - 0.5 and absf(o.z) < (s.vessel._len + mark.v._len) * 0.25


## Вести их судно к нашему борту: sp - не быстрее. Сперва обходит наш нос или корму, потом встаёт вдоль борта в стороне, и только
## ровно стоящее подпускают вплотную. Иначе упрётся носом в нос и потащит нас за собой.
func _guide(sp: float, dt: float) -> void:
	var v := mark.v
	var mine := s.vessel
	var t := mine.global_transform
	var o := t.affine_inverse() * v.global_position
	if _side == 0.0 or absf(o.x) > (mine._wide + v._wide) * 0.5 + 2.0:
		_side = 1.0 if o.x >= 0.0 else -1.0  # сторону выбирают раз: перед самым носом она скакала бы туда-сюда
	var askew := _askew()
	var near := (mine._wide + v._wide) * 0.5
	var lane := near + 5.0 + sin(minf(absf(askew), PI * 0.5)) * v._len * 0.5
	var z := clampf(o.z, -mine._len * 0.12, mine._len * 0.12) if _hold_z == INF else _hold_z
	var right := (t.basis.x * Vector3(1, 0, 1)).normalized()
	var back := (t.basis.z * Vector3(1, 0, 1)).normalized()
	var base := (mine.linear_velocity * Vector3(1, 0, 1)).limit_length(SLOW) * 0.8  # идём вместе, но друг друга не разгоняем
	var to := Vector3.ZERO
	var yaw := clampf(askew * 1.5, -1.0, 1.0) * 0.5
	if _abeam():
		var x := absf(o.x)
		var want := near + 0.7 if absf(askew) < 0.25 else maxf(lane, near + 0.7)
		to = right * _side * clampf((want - x) * 0.5, -REEL, REEL) + back * clampf((z - o.z) * 0.4, -0.6, 0.6)
	else:
		# Своим ходом, носом вперёд: сначала вбок от нашего носа, потом вдоль борта.
		var by := Vector3(_side * (lane + 2.0), 0, o.z if absf(o.z) < (mine._len + v._len) * 0.5 else signf(o.z) * mine._len * 0.5) if absf(o.x) < near + 3.0 else Vector3(_side * lane, 0, z)
		var d := right * (by.x - o.x) + back * (by.z - o.z)
		var far := d.length()
		var me := (-v.global_basis.z * Vector3(1, 0, 1)).normalized()
		to = d.normalized() * minf(sp, 0.3 + far * 0.3)
		if far > 7.0:
			var turn := me.signed_angle_to(d.normalized(), Vector3.UP)
			yaw = clampf(turn, -1.0, 1.0) * 0.45
			to = me * sp * maxf(0.15, cos(turn))
	if v.freeze:
		# За краем подгруженного мира судно просто скользит по воде.
		v.global_position += to * dt
		v.global_rotation.y += yaw * dt
		return
	v.lead(base + to, 1.6, yaw, 2.0)


## Паруса долой: команда на абордаже, снасти тянут все, кто остался.
func _furl(v: Vehicle, dt: float) -> void:
	for p: Build.Piece in v.rig.spars + v.rig.lines:
		if p.data.has("sail") and float(p.data.get("up", 0.0)) > 0.0:
			if v == mark.v and not _sails.has(p):
				_sails[p] = float(p.data.up)
			p.data.up = move_toward(float(p.data.up), 0.0, dt * 0.3)


## Отпустили - ставят паруса обратно, не враз.
func _hoist() -> void:
	var v := mark.v
	var was := _sails.duplicate()
	if was.is_empty() or not is_instance_valid(v) or not v.is_inside_tree():
		return
	v.create_tween().tween_method(func(k: float) -> void:
		for p: Build.Piece in was:
			p.data.up = maxf(float(p.data.get("up", 0.0)), float(was[p]) * k), 0.0, 1.0, 6.0)


# --- борт к борту


func _grapple() -> void:
	step = "hook"
	_t = 0.0
	_held = 0.0
	_best = INF
	_idle = 0.0
	_jerk = 0.0
	_hold_z = INF
	s.go = false
	s.vessel.led = false
	mark.v.set_meta("grab", true)
	G.folk.dockside.wake(mark.v)
	mark.v.moored = false
	if mark.k:
		mark.k.chased = Vector3.ZERO
		mark.k.held = true
	G.snd.at("whistle", s.vessel.global_position, 0.0)
	G.say(Lang.t("Бросаем кошки, тянем их к борту!"), "ok")


## Сошлись: паруса у обоих долой, вёсла сушат, дальше борта сводит только канат.
func _pull(dt: float) -> void:
	var v := s.vessel
	_furl(v, dt)
	_furl(mark.v, dt)
	v.driven = false
	if not v.moored:
		v.lead(Vector3.ZERO, 0.8, 0.0, 0.6)
	if _hold_z == INF and gap() < Raid.GAP and absf(_askew()) < 0.35:
		_hold_z = (v.global_transform.affine_inverse() * mark.v.global_position).z  # здесь и держат
	_guide(1.4, dt)
	_rope = Raid.cords(_rope, mark.v, v, _side)


## Канаты рвёт рывок, а не время. И без рывка бросают, если тянут давно, а ближе не становится.
func _snapped(dt: float) -> bool:
	var space := gap()
	var apart := ((mark.v.linear_velocity - s.vessel.linear_velocity) * Vector3(1, 0, 1)).length()
	_jerk = _jerk + dt if apart > SNAP or space > maxf(20.0, _best + 12.0) else 0.0
	if space < _best - 0.3 or _hold_z != INF and space < Raid.GAP + 1.2:
		_best = minf(_best, space)
		_idle = 0.0
	else:
		_idle += dt
	return _jerk > 1.5 or step == "hook" and _idle > STUCK


## Полезли. Кто из чужих сдался, сидит; упрямые берутся за ножи.
func _cross() -> void:
	step = "loot"
	_t = 0.0
	var men := mark.men()
	fight = not _caught() and not men.is_empty()
	_spot = Mate.beside(mark.v, Mate.on_deck(mark.v, Vector3(0, 0, mark.v._len * 0.04)))
	_put = Mate.beside(s.vessel, Mate.on_deck(s.vessel, Vector3(0, 0, s.vessel._len * 0.04)))
	foes.clear()
	for i in men.size():
		var q: Person = men[i]
		var b := Held.new()
		b.op = self
		b.old = q.brain
		b.d.ship = mark.v
		b.d.at = mark.v.global_transform.affine_inverse() * q.global_position
		b.mode = "fight" if fight and (i > 0 or men.size() == 1) else "yield"
		b.seat = Mate.beside(mark.v, Mate.on_deck(mark.v, Vector3([0.3, -0.4, 0.6, -0.7, 0.0, 0.5][i % 6] * minf(1.0, mark.v._wide * 0.3), 0, mark.v._len * (0.20 + 0.035 * i))))
		q._drop_steps()
		q._carry("")
		q.brain = b
		foes.append(q)
	G.say(Lang.t("Наши лезут через борт! Там взялись за ножи") if fight else Lang.t("Наши на чужой палубе. Команда сдалась без боя"), "bad" if fight else "ok")
	if not fight:
		_till()


## Капитан отдаёт кассу.
func _till() -> void:
	var n := mark.purse()
	if n < 1:
		return
	mark.rob(n)
	s.add("coin", n)
	got.coin = int(got.get("coin", 0)) + n
	G.snd.ui("coin")
	G.say(Lang.t("Капитан отдал кассу: монет %d") % n, "ok")


## Кто ещё дерётся. Последний бросил нож - дело сделано; наших помяли - уходят ни с чем.
func _brawl() -> void:
	foes = foes.filter(func(q: Variant) -> bool: return is_instance_valid(q) and not (q as Person).dead)
	if not foes.any(func(q: Person) -> bool: return q.brain is Held and (q.brain as Held).mode == "fight"):
		fight = false
		_t = 0.0
		G.say(Lang.t("Бросили ножи, сдаются"), "ok")
		_till()
		return
	var weak := crew.values().filter(func(j: Dictionary) -> bool: return s.person(j.m) == null or s.person(j.m).hp < 22.0).size()
	if weak * 2 > crew.size() or _t > 75.0:
		G.say(Lang.t("Отбились: наших помяли, уходим ни с чем"), "bad")
		_back()


func _back() -> void:
	if step == "hook":
		_finish()  # через борт ещё не лезли
		return
	step = "back"
	_t = 0.0


func _home(j: Dictionary) -> bool:
	var q := s.person(j.m)
	return q == null or (j.d as Skipper.Deckhand).ship != mark.v and q.boarding == null


# --- груз


## Что взять следующим: [что, сколько за раз, лежит ли в таре]. Пусто - брать нечего.
func _next() -> Array:
	var all := mark.wares()
	for id: String in all:
		if int(all[id]) > 0 and Items.has(id):
			return [id, _armful(id, int(all[id])), false]
	for st: Dictionary in Hold.boxes(mark.v):
		if Stock.has(st.id):
			continue  # ядра и порох у пушек ни к чему
		for e: Dictionary in st.get("load", []):
			if int(e.get("n", 1)) > 0:
				return [str(e.id), _armful(str(e.id), int(e.get("n", 1))), true]
	return []


static func _armful(id: String, n: int) -> int:
	return clampi(int(LOAD / maxf(0.05, Items.weight({"id": id, "n": 1}))), 1, mini(n, 12))


func _grab(j: Dictionary) -> void:
	var e := _next()
	if e.is_empty():
		return
	if e[2]:
		if not Hold.take(mark.v, e[0], e[1]):
			return
	else:
		var all := mark.wares()
		all[e[0]] = int(all[e[0]]) - int(e[1])
		if int(all[e[0]]) <= 0:
			all.erase(e[0])
		if not mark.t.is_empty():
			G.folk.harbor._cargo(mark.v, all)
	j.bag = [e[0], e[1]]


func _stow(j: Dictionary) -> void:
	if (j.bag as Array).is_empty():
		return
	var id: String = j.bag[0]
	var n := int(j.bag[1])
	j.bag = []
	got[id] = int(got.get(id, 0)) + n
	if id == "coin":
		s.add(id, n)
		return
	var left := Hold.stow(s.vessel, id, n)
	if left > 0:
		s.add(id, left)  # последнее уберут к своим припасам, а больше не влезет
		_full = true


# --- люди


## Матрос игрока на абордаже. true - этим и занят. Зовёт Mate._aboard каждый кадр.
func hand(b: Mate, q: Person, dt: float) -> bool:
	if step == "" or step == "chase" or not is_instance_valid(mark.v):
		return false
	var j: Dictionary = crew.get(Plunder._key(b.m), {})
	if j.is_empty():
		return false
	var d: Skipper.Deckhand = j.d
	if d.ship == null or not is_instance_valid(d.ship):
		if b.post.is_empty():
			return false  # ещё поднимается на своё судно
		d.ship = s.vessel
		d.at = b.post.at
	q.ride(d.ship)
	b.task = ""
	b.tool = ""
	if b.down > 0.0:
		b.down -= dt
		d.stay(q)
		q.state = "sleep"
		return true
	j.beat = float(j.beat) - dt
	match step:
		"hook":
			_to_rail(j, q, d, b, dt)
		"loot", "choose":
			if d.ship != mark.v:
				_load_up(j, q, d, dt)
			elif fight:
				_strike(j, q, d, b, dt)
			elif step == "loot":
				_haul(j, q, d, b, dt)
			else:
				d.stay(q)
				_face(q, mark.v.global_transform * _spot)
		"back":
			if d.ship == mark.v:
				_leap(j, q, d, dt)
			elif not (j.bag as Array).is_empty():
				_load_up(j, q, d, dt)
			else:
				d.stay(q)
	if d.ship == s.vessel:
		b.post.at = d.at
		b.post.yaw = angle_difference(s.vessel.global_rotation.y, q._yaw)
	return true


static func _face(q: Person, at: Vector3) -> void:
	var w := at - q.global_position
	q._yaw = lerp_angle(q._yaw, atan2(-w.x, -w.z), 0.15)


## К своему борту, туда, где против него их борт, и тянуть канат.
func _to_rail(j: Dictionary, q: Person, d: Skipper.Deckhand, b: Mate, dt: float) -> void:
	var v := s.vessel
	var i: int = crew.values().find(j)
	var z := Skipper.Deckhand.abreast(v, mark.v, (i - crew.size() * 0.5 + 0.5) * 1.3)
	if j.rail == Vector3.INF or absf(z - (j.rail as Vector3).z) > 0.9:
		j.rail = Mate.beside(v, Mate.on_deck(v, Vector3(_side * v._wide * 0.30, 0, z)))
	if not d.go(q, j.rail, dt, 2.2):
		return
	_face(q, mark.v.global_position)
	q.state = "work"
	b.task = "haul"


## Через борт: сюда или обратно. Просвет разошёлся - ждут, пока подтянут.
func _leap(j: Dictionary, q: Person, d: Skipper.Deckhand, dt: float) -> void:
	var from := d.ship
	var to := s.vessel if from == mark.v else mark.v
	var e := signf((from.global_transform.affine_inverse() * to.global_position).x)
	var i: int = crew.values().find(j)
	var at := Mate.on_deck(from, Vector3(e * from._wide * 0.28, 0, Skipper.Deckhand.abreast(from, to, (i - crew.size() * 0.5 + 0.5) * 1.2)))
	if not d.go(q, at, dt, 1.9 if (j.bag as Array).is_empty() else 1.3):
		return
	if gap() < Raid.GAP + 1.2:
		d.cross(q, to, Vector3(signf((to.global_transform.affine_inverse() * from.global_position).x) * to._wide * 0.26, 0, (to.global_transform.affine_inverse() * q.global_position).z))


## На своей палубе: ношу - в трюм, и снова за борт, пока есть за чем.
func _load_up(j: Dictionary, q: Person, d: Skipper.Deckhand, dt: float) -> void:
	if not (j.bag as Array).is_empty():
		if d.go(q, _put, dt, 1.4) or d.at.distance_to(_put) < 1.3:
			G.snd.at("place_wood2", q.global_position, -6.0)
			q._carry("")
			_stow(j)
		return
	if step == "loot" and (fight or not j.over or not _full and not _next().is_empty()):
		j.over = true
		_leap(j, q, d, dt)
		return
	d.stay(q)


## Взять ношу и нести к себе.
func _haul(j: Dictionary, q: Person, d: Skipper.Deckhand, b: Mate, dt: float) -> void:
	if not (j.bag as Array).is_empty():
		_leap(j, q, d, dt)
		return
	if _full or _next().is_empty():
		d.stay(q)
		return
	if not d.go(q, _spot, dt, 1.8) and d.at.distance_to(_spot) > 1.5:
		j.dig = 0.0
		return
	d.stay(q)
	j.dig = float(j.dig) + dt
	b.task = "bail"
	q.state = "work"
	if float(j.dig) > 1.8:
		j.dig = 0.0
		_grab(j)
		if not (j.bag as Array).is_empty():
			q._carry(str(j.bag[0]))


## Драка: подходит к ближнему с ножом и бьёт, пока тот не бросит.
func _strike(j: Dictionary, q: Person, d: Skipper.Deckhand, b: Mate, dt: float) -> void:
	var best: Person = null
	var bd := INF
	for o: Variant in foes:
		if is_instance_valid(o) and not (o as Person).dead and (o as Person).brain is Held and ((o as Person).brain as Held).mode == "fight":
			var far := (o as Person).global_position.distance_to(q.global_position)
			if far < bd:
				bd = far
				best = o
	if best == null:
		d.stay(q)
		return
	b.tool = "knife_iron"
	if bd > 1.5:
		d.go(q, (best.brain as Held).d.at, dt, 2.2)
		return
	d.stay(q)
	_face(q, best.global_position)
	b.task = "stab"
	q.state = "work"
	if float(j.beat) <= 0.0:
		j.beat = 1.2
		q._work = 0.0
		(best.brain as Held).struck(best, 9.0)


# --- кончили


## Вернулись на борт: чужих людей отпускают вместе с судном или в шлюпке, а добычу считают.
func _finish() -> void:
	var m := mark
	var who := crew.values().map(func(j: Dictionary) -> Dictionary: return j.m).filter(func(o: Dictionary) -> bool: return o in s.mates)
	var loot := got
	var kept := take and m.ok()
	var at := m.v.global_position if is_instance_valid(m.v) else s.vessel.global_position
	var men := _let_go(kept)
	if kept:
		_seize(m, men)
	elif is_instance_valid(m.v):
		_free(m)
	_end()
	if loot.is_empty() and not kept:
		return
	Treasure.spoils(s, at)
	G.say(Lang.t("Добыча: %s") % Court.list_of(loot) if not loot.is_empty() else Lang.t("Судно взяли без груза"), "ok")
	var cost := 0.0
	for id: String in loot:
		cost += (1.0 if id == "coin" else float(Folk.price(id))) * int(loot[id])
	if War.stance(G.folk.elder.village(), m.town) != "foe":
		s.plunder.earned(loot, who)
	# Отпущенные дойдут до порта и расскажут. Видели с берега - знают уже сейчас.
	var far := G.flat(at).distance_to(G.flat(m.town.p))
	var when := 0.0 if _watched(m.town, at) else 0.04 + far / (1300.0 if kept else 2900.0)
	s.plunder.tells.append({"t": G.sky.time + when, "v": m.town.id, "cost": cost + (Hole.worth(m.v) if kept else 0.0), "at": G.arr(at)})


## Видел ли кто-нибудь с берега. Сами ограбленные не в счёт: им до своих ещё плыть.
static func _watched(town: Dictionary, p: Vector3) -> bool:
	return G.folk.people.any(func(q: Variant) -> bool: return is_instance_valid(q) and (q as Person).village.get("id", "") == town.id and (q as Person).state != "sleep" and not (q as Person).brain is Harbor.Hand and not (q as Person).brain is Held and not (q as Person).brain is Oar and (q as Person).global_position.distance_to(p) < Gossip.EYES * 2.0)


## Чужие люди снова сами по себе. Судно забрали - отдаёт их, чтобы посадить в шлюпку.
func _let_go(kept: bool) -> Array:
	var out := []
	for o: Variant in foes:
		if not is_instance_valid(o) or (o as Person).dead or not (o as Person).brain is Held:
			continue
		var q := o as Person
		if kept:
			out.append(q)
			continue
		(q.brain as Held).release(q)
	foes.clear()
	return out


## Судно наше: кому служило, забыто, а его люди уходят в шлюпке.
func _seize(m: Mark, men: Array) -> void:
	var v := m.v
	if m.k:
		m.k.men.clear()
		m.k.gone = true
	else:
		m.t.prize = true
		for q: Variant in G.folk.harbor._men.get(m.t.id, []):
			if is_instance_valid(q) and not q in men:
				men.append(q)
		v.remove_meta("load")
		var c := v.get_node_or_null("cargo")
		if c:
			c.queue_free()
	if War.stance(G.folk.elder.village(), m.town) == "foe":
		G.folk.hole._prize(v, m.town)
	v.folk = ""
	v.remove_meta("grab")
	Breaker.mark(v, "prize")
	v.moored = true
	var boat := Jolly.new()
	G.folk.add_child(boat)
	boat.launch(v, men, -_side)
	G.say(Lang.t("Судно твоё, стоит на якоре рядом. Людей на него ставят здесь же, на экране отряда: «Место службы»"), "ok")


func _free(m: Mark) -> void:
	var v := m.v
	v.remove_meta("grab")
	_hoist()
	if m.k:
		m.k.robbed = true
		m.k.held = false
		m.k.chased = Vector3.ZERO
		m.k._said = true
		m.k._life = maxf(m.k._life, 90.0)
	elif not got.is_empty():
		m.t.robbed = true
	if not m.t.is_empty():
		m.t.last = G.sky.time
		if m.t.get("tramp", false) and not m.t.get("wreck", false):
			Dockside.still(v)
	G.say(Lang.t("Отцепились. Судно пошло своей дорогой"))


## Бросить дело на полпути: что уже взято, остаётся у нас.
func _drop(text: String) -> void:
	if text != "":
		G.say(text, "bad" if step != "chase" else "")
	if step in ["loot", "choose", "back"] and mark and mark.ok():
		take = false
		_finish()
		return
	_let_go(false)
	if mark and is_instance_valid(mark.v):
		if mark.k and is_instance_valid(mark.k):
			mark.k.held = false
			mark.k.chased = Vector3.ZERO
		_hoist()
		var grabbed := mark.v.has_meta("grab")
		mark.v.remove_meta("grab")
		if grabbed and mark.t.get("tramp", false) and not mark.t.get("wreck", false) and not mark.v.sunk:
			Dockside.still(mark.v)
	_end()


func _end() -> void:
	for j: Dictionary in crew.values():
		var q := s.person(j.m)
		_stow(j)
		if q == null or not q.brain is Mate:
			continue
		q._carry("")
		var b := q.brain as Mate
		var d: Skipper.Deckhand = j.d
		if d.ship != null and is_instance_valid(d.ship) and d.ship != s.vessel and is_instance_valid(s.vessel):
			# Остался на чужой палубе, а борта разошлись: за борт и к своим, там подадут конец.
			b.afoot = true
			b.post = {}
			Boarding.dive(q, d.ship, signf((d.ship.global_transform.affine_inverse() * s.vessel.global_position).x))
	crew.clear()
	if is_instance_valid(_rope):
		_rope.queue_free()
	_rope = null
	_sails = {}
	_side = 0.0
	if mark and is_instance_valid(mark.v):
		mark.v.remove_meta("prey")
	step = ""
	mark = null
	got = {}
	fight = false
	_fear = 0.0
	if is_instance_valid(s.vessel):
		s.go = false
		s.vessel.led = false
		s.vessel.battery.cease()


# --- запись


## Посреди дела в записи остаётся только то, что уже в трюме: после загрузки люди на своём судне, а долю ждут.
func save() -> Dictionary:
	if got.is_empty() or mark == null or not is_instance_valid(mark.v):
		return {}
	return {"got": got.duplicate(), "who": crew.keys(), "v": mark.town.id, "at": G.arr(mark.v.global_position)}


## Чужой человек, пока на его судне хозяйничают.
class Held extends Brain:
	var op: Prize
	var old: Brain  # чем жил до этого: вернётся к прежнему
	var d := Skipper.Deckhand.new()
	var mode := "yield"  # yield - сидит, fight - дерётся
	var seat := Vector3.ZERO
	var _hit := 0.6

	func _init() -> void:
		ghost = true

	func label(q: Person) -> String:
		return "%s, %s" % [q.pname, Lang.t("отбивается") if mode == "fight" else Lang.t("сдался")]

	func options(_a: Acts, _q: Person) -> bool:
		return true  # не до разговоров

	func hurt(q: Person, who: Node3D) -> void:
		if old:
			old.hurt(q, who)  # за кровь спросят, как и раньше: см. Harbor.slain
		if q.hp < GIVES:
			mode = "yield"

	## Удар матроса игрока: больно, но не насмерть. Кому хватит, тот бросает нож.
	func struck(q: Person, dmg: float) -> void:
		q.hp = maxf(18.0, q.hp - dmg)
		G.snd.any("thud", 1, q.global_position)
		if G.rng.randf() < 0.4:
			G.snd.say(q, "hurt", 1.0)
		if q.hp < GIVES:
			mode = "yield"

	func release(q: Person) -> void:
		if old is Skipper.Deckhand:
			(old as Skipper.Deckhand).at = d.at
		elif old is Harbor.Hand:
			(old as Harbor.Hand).at = d.at
		q._get_up()
		q.state = "idle"
		q.brain = old

	func drive(q: Person, dt: float) -> Array:
		task = ""
		tool = ""
		if op == null or not op.on() or not is_instance_valid(d.ship) or d.ship.lost:
			if old:
				release(q)
			else:
				done = true
			return [Vector3.ZERO, 0.0]
		q.ride(d.ship)
		q.collision_layer = G.LAYER_BODY if q.global_position.distance_to(G.player.global_position) < 14.0 else 0
		if mode == "yield":
			if d.go(q, seat, dt, 1.5):
				q.state = "sit"
				Prize._face(q, d.ship.global_transform * op._spot)
			return [Vector3.INF, 1.5 if q.state == "walk" else 0.0]
		var near: Person = null
		var bd := 9.0
		for j: Dictionary in op.crew.values():
			var o := op.s.person(j.m)
			if o and o.boarding == null and (j.d as Skipper.Deckhand).ship == d.ship and (o.brain as Mate).down <= 0.0:
				var far := o.global_position.distance_to(q.global_position)
				if far < bd:
					bd = far
					near = o
		tool = "knife_iron"
		if near == null:
			d.stay(q)
			return [Vector3.INF, 0.0]
		if bd > 1.5:
			d.go(q, d.ship.global_transform.affine_inverse() * near.global_position, dt, 1.8)
			return [Vector3.INF, 1.8]
		d.stay(q)
		Prize._face(q, near.global_position)
		task = "stab"
		q.state = "work"
		_hit -= dt
		if _hit < 0.0:
			_hit = 1.6
			q._work = 0.0
			G.snd.any("thud", 1, near.global_position)
			if G.rng.randf() < 0.35:
				(near.brain as Mate).floored(near, 5.0, 8.0)
		return [Vector3.INF, 0.0]


## Шлюпка с отпущенной командой: спускаются в неё по борту и гребут к берегу, пока не скроются из виду.
class Jolly extends Node3D:
	const SEATS: Array[Vector3] = [Vector3(0.0, 0.30, 1.25), Vector3(0.28, 0.30, 0.2), Vector3(-0.28, 0.30, 0.2), Vector3(0.28, 0.30, -0.7), Vector3(-0.28, 0.30, -0.7), Vector3(0.0, 0.30, -1.35)]
	var men: Array = []
	var to := Vector3.INF
	var from: Vehicle = null  # от чьего борта
	var side := 1.0
	var _t := 0.0
	var _sp := 0.0

	func launch(v: Vehicle, list: Array, e: float) -> void:
		from = v
		side = e
		men = list.filter(func(q: Variant) -> bool: return is_instance_valid(q) and not (q as Person).dead)
		add_child(Squad.boat_node())
		var p := v.global_transform * Vector3(e * (v._wide * 0.5 + 1.5), 0, 0)
		global_transform = Transform3D(Basis(Vector3.UP, v.global_rotation.y), _afloat(p))
		reset_physics_interpolation()
		to = Exodus.shore_near(global_position, 900.0)
		if to == Vector3.INF:
			to = global_position + ((global_position - G.player.global_position) * Vector3(1, 0, 1)).normalized() * 900.0
		for i in men.size():
			var q: Person = men[i]
			var b := Oar.new()
			b.boat_ = self
			b.i = i
			q._get_up()
			q.brain = b
			Boarding.send(q, global_transform * SEATS[i % SEATS.size()], self, v)

	static func _afloat(p: Vector3) -> Vector3:
		var l := G.water.level(p)
		return Vector3(p.x, (l if l > -900.0 else p.y) + 0.05, p.z)

	func _physics_process(dt: float) -> void:
		men = men.filter(func(q: Variant) -> bool: return is_instance_valid(q) and not (q as Person).dead)
		_t += dt
		if men.is_empty():
			if Rim.unseen(global_position) or _t > 300.0:
				queue_free()
			return
		var all := men.all(func(q: Person) -> bool: return q.boarding == null)
		_sp = move_toward(_sp, 1.5 if all or _t > 40.0 else 0.0, dt * 0.4)
		var d := (to - global_position) * Vector3(1, 0, 1)
		if is_instance_valid(from):
			# Сперва в сторону от борта, а не сквозь него.
			var o := from.global_transform.affine_inverse() * global_position
			if absf(o.x) < from._wide * 0.5 + 9.0 and absf(o.z) < from._len * 0.5 + 6.0:
				d = from.global_basis.x * side * Vector3(1, 0, 1)
		var yaw := lerp_angle(global_rotation.y, atan2(-d.x, -d.z), minf(1.0, dt * 0.5 * _sp))
		global_transform = Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, sin(_t * 1.1) * 0.03), _afloat(global_position - Vector3(sin(yaw), 0, cos(yaw)) * _sp * dt))
		if Seaway.depth(global_position) < 0.5 and _t > 5.0:
			for q: Person in men:
				Leaver.send(q)
			men.clear()
		elif _t > 20.0 and global_position.distance_to(G.player.global_position) > 90.0 and Rim.unseen(global_position):
			for q: Person in men:
				G.folk.people.erase(q)
				q.queue_free()
			queue_free()


class Oar extends Brain:
	var boat_: Jolly
	var i := 0

	func _init() -> void:
		ghost = true

	func label(q: Person) -> String:
		return "%s, %s" % [q.pname, Lang.t("уходит на вёслах к берегу")]

	func options(_a: Acts, _q: Person) -> bool:
		return true

	func drive(q: Person, _dt: float) -> Array:
		if not is_instance_valid(boat_):
			done = true
			return [Vector3.ZERO, 0.0]
		q.global_position = boat_.global_transform * Jolly.SEATS[i % Jolly.SEATS.size()]
		q._yaw = boat_.global_rotation.y + (PI if i % 5 != 0 else 0.0)
		q.velocity = Vector3.ZERO
		q.collision_layer = 0
		q.state = "sit"
		task = "row" if i in [1, 2] and boat_._sp > 0.3 else ""
		return [Vector3.INF, 0.0]
