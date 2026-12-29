class_name Trespass
extends RefCounted
## Чужой дом. Ночью шум будит хозяев: просят уйти до утра. Днём кто-то из жильцов приходит и присматривает, потом ворчит, что
## это его дом, а засидевшегося может и стукнуть. Добрым знакомым прощают больше и рук на них не поднимают. Ушёл - успокоились,
## но до конца дня помнят: второй раз терпения меньше.

const ENTER := 4.0  # секунд: заглянул и вышел - не гость и не вор
const FAR := 60.0  # дальше за жильцом не бегут, подойдёт сосед
const NIGHT: Array[float] = [25.0, 16.0]  # до второго предупреждения и до злости
const DAY: Array[float] = [48.0, 25.0, 13.0]  # до ворчания, последнего предупреждения и кулаков
const WAKE := 2.6  # столько шума поднимет того, кто спит вплотную
const FRIEND := 50  # с такой репутацией не бьют
const HIT := 6.0
const FINE := 4  # репутации за каждый удар

var room: Dictionary = {}  # где сейчас игрок: {v, home, gate, t, stage, since, angry}
var _t := 0.0
var _doors := {}  # деревня и дом -> [до каких пор верно, дорога]
var _heard := {}  # спящий -> сколько шума уже слышал
var _was := {"door": false, "chest": false, "air": false}
var _seen := {}  # что сказали и когда: для проверок


func tick(dt: float) -> void:
	_t += dt
	if _t < 0.2:
		return
	dt = _t
	_t = 0.0
	var p := G.player
	if p.dead or not p.active or p.spared or p.vehicle or not G.folk.jail.on.is_empty():
		_leave()
		return
	var now := where(p.global_position)
	if now.is_empty() or not room.is_empty() and now.key != room.key:
		_leave()
		if now.is_empty():
			return
	if room.is_empty():
		room = now
		room.merge({"t": 0.0, "stage": 0, "since": 0.0, "hits": 0, "called": false})
		_heard.clear()
		_was = {"door": _door_open(), "chest": false, "air": false}
	room.t = float(room.t) + dt
	if G.hud.screen is TalkScreen:
		return  # разговаривает с людьми, а не слоняется
	var men := tenants(room)
	if _night():
		_noise(men, dt)
		if (room.get("men", []) as Array).is_empty():
			return
	elif not room.called and float(room.t) > (ENTER if not _kid(room, true) else ENTER * 0.5):
		room.called = _call(men)
		if not room.called:
			room.t = 0.0  # все спят или далеко: спохватятся чуть позже
	_press(dt)


## В чьём доме точка: {key, v, home, gate}. Пусто - на улице, в общем месте или у себя.
func where(at: Vector3) -> Dictionary:
	var v := G.folk.at(at, 90.0)
	if v.is_empty() or not is_instance_valid(v.get("crew")):
		return {}
	if G.player.home != Vector3.INF and G.player.home.distance_to(at) < 5.0:
		return {}  # здесь у него своя постель
	if G.folk.elder.at_home(at):
		return {}  # этот дом ему дала деревня
	for d: Vector3 in G.folk.dwellings(v):
		if G.flat(d - at).length() > 6.5 or absf(d.y - at.y) > 2.2:
			continue
		var key := "%s:%d:%d:%d" % [v.id, roundi(d.x), roundi(d.y), roundi(d.z)]
		var m: Array = _doors.get(key, [])
		if m.is_empty() or int(m[0]) < Time.get_ticks_msec():
			if _doors.size() > 40:
				_doors.clear()
			m = [Time.get_ticks_msec() + 6000, Doorway.of(v, d + Vector3(0, 0.4, 0))]
			_doors[key] = m
		var g: Dictionary = m[1]
		if not g.is_empty() and Doorway.inside(g, at):
			return {"key": key, "v": v, "home": d + Vector3(0, 0.4, 0), "gate": g}
	return {}


## Кто здесь живёт, взрослые.
static func tenants(r: Dictionary) -> Array[Person]:
	var out: Array[Person] = []
	for q in G.folk.people:
		if is_instance_valid(q) and q.village == r.v and not q.kid and not q.guest and (q.brain == null or q.brain is Host) and G.flat(q.home - (r.home as Vector3)).length() < 0.8 and absf(q.home.y - (r.home as Vector3).y) < 1.0:
			out.append(q)
	return out


static func _night() -> bool:
	var h := G.sky.hour()
	return h > 22.0 or h < 5.8


## Сколько терпят: у своего человека вдвое дольше, у недоброго вдвое меньше, а кто сегодня уже тут слонялся - ещё меньше.
static func patience(v: Dictionary) -> float:
	var k := clampf(1.0 + float(v.rep) / 60.0, 0.5, 2.0)
	var was: Array = v.get("pry", [])
	if not was.is_empty() and int(was[0]) == G.sky.day():
		k *= maxf(0.35, pow(0.6, int(was[1])))
	return k


# --- ночь


func _door_open() -> bool:
	var d: Build.Piece = G.build.parts.get(int(room.gate.door))
	return d != null and bool(d.data.get("open", false))


## Насколько сейчас шумит игрок: шаги, прыжки, дверь, сундук, огонь в руке. Крадущегося почти не слышно.
func _loud(dt: float) -> float:
	var p := G.player
	var sp := p.ground_speed()
	var n := 0.012 * dt
	if sp > 0.4:
		n += (0.035 if p.want_crouch else 1.0 if sp > 4.2 else 0.36) * dt
	if p.hands.lit():
		n += 0.10 * dt
	if p.hands.busy:
		n += 0.5 * dt
	var air := not p.is_on_floor()
	if _was.air and not air:
		n += 0.2 if p.want_crouch else 0.8
	_was.air = air
	var door := _door_open()
	if door != _was.door:
		n += 0.3 if p.want_crouch else 0.7
	_was.door = door
	var chest: bool = G.hud.screen is ChestScreen
	if chest and not _was.chest:
		n += 0.3 if p.want_crouch else 0.6
	_was.chest = chest
	return n


## Спящие слышат тем лучше, чем ближе. Первым просыпается один, остальные - если тот не справился.
func _noise(men: Array[Person], dt: float) -> void:
	if not (room.get("men", []) as Array).is_empty():
		return
	var n := _loud(dt)
	for q in men:
		var i := q.get_instance_id()
		var d := q.global_position.distance_to(G.player.global_position)
		_heard[i] = maxf(0.0, float(_heard.get(i, 0.0)) + n * clampf(1.25 - d * 0.16, 0.2, 1.1) - 0.008 * dt)
		if q.state != "sleep" or float(_heard[i]) > WAKE * (0.75 + 0.5 * float(q.seed_v % 100) / 100.0):
			_post(q, true)
			return


## Поставить человека присматривать за гостем.
func _post(q: Person, night: bool) -> void:
	var b := Host.new()
	b.of = self
	b.gate = room.gate
	b.night = night
	b.rise = 1.4 if q.state == "sleep" else 0.0
	q._drop_steps()
	q._way.clear()
	if q._lying:
		q._get_up()
		q.state = "sit"
	q.brain = b
	(room.get_or_add("men", []) as Array).append(q)


# --- день


## Дети сами чужого не гонят: смотрят и зовут старших.
func _kid(r: Dictionary, quiet := false) -> bool:
	for q in G.folk.people:
		if is_instance_valid(q) and q.kid and q.village == r.v and q.brain == null and q.state != "sleep" and q.global_position.distance_to(G.player.global_position) < 9.0:
			if not quiet:
				var d := G.player.global_position - q.global_position
				q._yaw = atan2(-d.x, -d.z)
				_tell(q, Lang.t("Мама! Тут кто-то чужой!") if q.seed_v % 2 else Lang.t("Папа, а кто это у нас дома?"))
			return true
	return false


## Позвать хозяина: ближайшего из жильцов, а нет никого - соседа.
func _call(men: Array[Person]) -> bool:
	var at := G.player.global_position
	var best: Person = null
	var bs := FAR
	for q in men:
		var d := q.global_position.distance_to(at)
		if q.state != "sleep" and q._talk <= 0.0 and d < bs:
			bs = d
			best = q
	if best == null:
		bs = 40.0
		for q in G.folk.people:
			if is_instance_valid(q) and q.village == room.v and not q.kid and not q.guest and q.brain == null and q.state != "sleep" and q._talk <= 0.0 and not q._load.visible and q.global_position.distance_to(at) < bs:
				bs = q.global_position.distance_to(at)
				best = q
	if best == null:
		return false
	_kid(room)
	_post(best, false)
	return true


# --- терпение


## Время идёт, пока хозяин стоит рядом и видит гостя.
func _press(dt: float) -> void:
	var men: Array = (room.get("men", []) as Array).filter(func(q: Variant) -> bool: return is_instance_valid(q) and (q as Person).brain is Host)
	room.men = men
	if men.is_empty():
		return
	var q := men[0] as Person
	var b := q.brain as Host
	if not b.here(q):
		return
	var v: Dictionary = room.v
	var k := patience(v)
	var again: bool = (v.get("pry", [-1, 0]) as Array)[0] == G.sky.day()
	if not b.met:
		b.met = true
		room.since = 0.0
		if b.night:
			_tell(q, _line(q, [Lang.t("Ты чего тут? Уходи, утром приходи"), Lang.t("Ночь на дворе! Ступай, утром поговорим"), Lang.t("Кто здесь?.. А ну иди отсюда, дай людям поспать")]) if not again else Lang.t("Опять ты! Сказано же: утром"))
		else:
			_tell(q, _line(q, [Lang.t("Помочь чем?"), Lang.t("Ищешь кого?"), Lang.t("Заходи, раз уж зашёл. Дело какое?")]) if not again else Lang.t("Снова ты? Чего тебе у нас дома?"))
		return
	room.since = float(room.since) + dt
	var need: Array[float] = NIGHT if b.night else DAY
	var s := int(room.stage)
	if s < need.size():
		if float(room.since) < need[s] * k:
			return
		room.since = 0.0
		room.stage = s + 1
		_remember(v)
		if b.night:
			if s == 0:
				_tell(q, _line(q, [Lang.t("Я не шучу. Уходи, дети спят"), Lang.t("Ты меня слышишь? Дверь вон там")]))
				for o in tenants(room):
					if o.state == "sleep":
						_post(o, true)  # разбудил весь дом
			else:
				_tell(q, Lang.t("Ну всё, хватит!"))
		elif s == 0:
			_tell(q, _line(q, [Lang.t("Это мой дом вообще-то"), Lang.t("Я тут живу, если что. Долго ещё?"), Lang.t("У себя дома так же ходи, а тут мой")]))
		elif s == 1:
			_tell(q, Lang.t("Последний раз прошу: выйди по-хорошему"))
		else:
			_tell(q, Lang.t("Ну всё, сам напросился!") if int(v.rep) < FRIEND else Lang.t("Был бы ты чужой - выставил бы. Имей совесть, выйди"))
		return
	if int(v.rep) >= FRIEND:
		# Друга не бьют, но осадок остаётся.
		if float(room.since) > 20.0:
			room.since = 0.0
			v.rep = int(v.rep) - 1
			_tell(q, _line(q, [Lang.t("Всё стоишь? Друзья так не делают"), Lang.t("Эх. А я-то думал, мы ладим")]))
		return
	b.polite = false
	b.fight = G.player.health > 22.0 and int(room.hits) < 5


## Удар хозяина: больно, но не насмерть.
func hit(q: Person) -> void:
	room.hits = int(room.hits) + 1
	var v: Dictionary = room.v
	v.rep = int(v.rep) - FINE
	q._work = 0.0
	G.player.hurt(HIT, Lang.t("вытолкал хозяин дома"))
	G.say(Lang.t("%s: вон из моего дома! Репутация %d") % [q.pname, int(v.rep)], "bad")
	G.snd.say(q, "ask", 2.0)
	_seen.hit = int(_seen.get("hit", 0)) + 1


func _remember(v: Dictionary) -> void:
	if room.get("noted", false):
		return
	room.noted = true
	var was: Array = v.get("pry", [-1, 0])
	v.pry = [G.sky.day(), (int(was[1]) if int(was[0]) == G.sky.day() else 0) + 1]


## Вышел: кто присматривал, расходятся.
func _leave() -> void:
	if room.is_empty():
		return
	for q: Variant in room.get("men", []):
		if is_instance_valid(q) and (q as Person).brain is Host:
			var b := (q as Person).brain as Host
			b.fight = false
			b.polite = true
			b.gone = 2.2
			if b.met and int(room.stage) > 0 and room.men[0] == q:
				_tell(q, Lang.t("Вот и славно. Утром приходи") if b.night else Lang.t("То-то же"))
	room = {}


static func _line(q: Person, all: Array) -> String:
	return all[(q.seed_v / 3 + G.sky.day()) % all.size()]


func _tell(q: Person, what: String) -> void:
	G.snd.say(q, "ask" if q.seed_v % 2 else "mm", 0.0)
	G.say("%s: %s" % [q.pname, what])
	_seen.said = what
	_seen.n = int(_seen.get("n", 0)) + 1
	if q.brain is Host:
		(q.brain as Host).word = what


# --- хозяин


## Присматривает за гостем: пришёл, встал сбоку от двери, не загораживая выхода, ходит следом и не спускает глаз.
class Host extends Brain:
	var of: Trespass
	var gate: Dictionary
	var night := false
	var met := false
	var fight := false
	var gone := -1.0  # гость вышел: ещё немного постоит и вернётся к своим делам
	var rise := 0.0  # садится на постели, протирает глаза
	var word := ""
	var _bite := 0.8
	var _late := 0.0

	func _init() -> void:
		polite = true

	func label(q: Person) -> String:
		return q.title() + ("\n" + word if word != "" else "")

	func hurt(q: Person, who: Node3D) -> void:
		if who == G.player:
			q.brain = null  # дальше обычная обида: см. Person.hurt

	## В доме ли он и видит ли гостя.
	func here(q: Person) -> bool:
		return Doorway.inside(gate, q.global_position) and rise <= 0.0

	func drive(q: Person, dt: float) -> Array:
		task = ""
		if gone >= 0.0:
			gone -= dt
			if gone < 0.0:
				done = true
			_face(q, G.player.global_position, dt)
			return [Vector3.ZERO, 0.0]
		if rise > 0.0:
			rise -= dt
			if rise <= 0.0:
				q.state = "idle"
			_face(q, G.player.global_position, dt)
			return [Vector3.ZERO, 0.0]
		var f: Transform3D = gate.f
		if not here(q):
			_late += dt
			if _late > 40.0:
				done = true  # не добрался: дела важнее
			var foot: Vector3 = (gate.way as PackedVector3Array)[-1]
			var v := Brain.to(q, foot)
			if v.length() > 0.8:
				return [v, 3.0 if v.length() > 6.0 else 2.0]
			q._gate = gate
			q._way = Doorway.back(gate)
			q._exit = true
			q._pause = 0.0
			return [Vector3.ZERO, 0.0]
		var me := G.player.global_position
		var d := Brain.to(q, me)
		if fight:
			_bite -= dt
			if d.length() > 1.35:
				return [d.normalized(), 2.2]
			_face(q, me, dt)
			if _bite < 0.0:
				_bite = 2.4
				of.hit(q)
			return [Vector3.ZERO, 0.0]
		# Место в комнате: сбоку от двери, подальше от гостя, или в двух шагах от него, если тот ушёл вглубь.
		var g := f.affine_inverse() * me
		var side := -1.0 if g.x > 0.0 else 1.0
		var half := float(gate.half)
		var spot := Vector3(side * minf(half - 0.55, 1.5), float(gate.y), 0.75)
		if d.length() > 3.2:
			var o := (q.global_position - me) * Vector3(1, 0, 1)
			spot = f.affine_inverse() * (me + o.normalized() * 2.1)
			spot.x = clampf(spot.x, 0.55 - half, half - 0.55)
			spot.z = clampf(spot.z, 0.7, float(gate.deep) - 0.6)
			if spot.z < 1.6 and absf(spot.x) < 0.95:
				spot.x = 0.95 * (signf(spot.x) if absf(spot.x) > 0.05 else side)  # выход всегда свободен
		var mine := f.affine_inverse() * q.global_position
		var block := mine.z < 1.5 and absf(mine.x) < 0.8
		var to := Brain.to(q, f * spot)
		if (block or d.length() > 3.2 or d.length() < 1.0 or not met) and to.length() > 0.45:
			return [to, 1.4]
		_face(q, me, dt)
		return [Vector3.ZERO, 0.0]

	static func _face(q: Person, at: Vector3, dt: float) -> void:
		var d := at - q.global_position
		q._yaw = lerp_angle(q._yaw, atan2(-d.x, -d.z), 1.0 - exp(-dt * 6.0))
