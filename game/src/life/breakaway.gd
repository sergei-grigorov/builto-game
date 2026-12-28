class_name Breakaway
extends Node3D
## Уйти с чужого судна на его шлюпке. В одиночку её травят по очереди: сперва один конец, потом другой, тали скрипят. Хватились -
## окрик, вторая шлюпка с гребцами и предупредительный выстрел, потом бьют по беглецу: из пушек, если борт повёрнут, иначе из луков.
## Скрылся в темноте или ушёл далеко - отстают. Догнали - «Поднимайся на борт», и всё сначала, только строже. Кого отпустили по
## доброй воле, тому шлюпку спускают сами и дают припасов, и никто за ним не гонится.

const PULL := 0.17  # на сколько уходит один конец за одно движение
const EARS := 9.0  # на столько слышен скрип талей
const SIGHT := 150.0  # днём шлюпку видно отсюда
const NIGHT := 55.0
const LOST := 210.0  # дальше не гонятся
const PATIENT := 170.0  # секунд погони
const BOW := 62.0
const GUN := 170.0
const HAIL := 6.0  # от окрика до первого выстрела

static var now: Breakaway = null

var ship: Vehicle
var trip: Dictionary = {}
var squad: Squad = null  # кто гонится
var free := false  # отпустили сами
var ends := Vector2.ZERO  # сколько вытравлено с носа и с кормы, 0..1
var side := 1.0
var boat: Vehicle = null  # уже на воде
var step := "lower"  # lower, wait, off, chase, caught
var noticed := false
var _hull: Node3D
var _t := 0.0
var _look := 0.0
var _shot := 0.0
var _shots := 0
var _told := false
var _no := 0
var chaser: Chaser = null


# --- кнопки


## Действия на чужой палубе у борта и в самой шлюпке.
static func offer(a: Acts) -> void:
	var p := G.player
	if now != null and is_instance_valid(now):
		now._options(a)
		return
	var v := p.deck
	if not is_instance_valid(v) or v.folk == "" or p.vehicle or p.climbing or v._len < 9.0 or p.rest != "":
		return
	var t := G.folk.culprit._trip()
	if t.is_empty() and not _own(v):
		return
	var l := v.global_transform.affine_inverse() * p.global_position
	if absf(l.x) < v._wide * 0.24 or absf(l.z) > v._len * 0.36 or Repair.ground(v, l.x, l.z, l.y + 6.0) > l.y + 1.6:
		return  # только у борта и под открытым небом
	a.list.append(Acts.act(Lang.t("Спускать шлюпку"), "boat", "saw", 1.0, func() -> void: begin(v, t, signf(l.x)), true))


## Судно бывших своих: рейса у него нет, а игрок на нём был или остался.
static func _own(v: Vehicle) -> bool:
	var s := G.folk.culprit.jailer
	return s != null and s.sea and s.vessel == v


static func begin(v: Vehicle, t: Dictionary, e: float, allowed := false) -> Breakaway:
	if now != null and is_instance_valid(now):
		now._pull()
		return now
	var b := Breakaway.new()
	b.ship = v
	b.trip = t
	b.side = e if e != 0.0 else 1.0
	b.free = allowed
	now = b
	G.folk.add_child(b)
	b.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	b._hull = Squad.boat_node()
	b.add_child(b._hull)
	b._hang()
	if not allowed:
		if v.linear_velocity.length() > 1.2 or t.get("leg", "") in ["out", "home"] and not t.get("stop", false):
			G.say(Lang.t("Судно на ходу: шлюпку может захлестнуть. Трави осторожно"), "bad")
		b._pull()
	return b


func _options(a: Acts) -> void:
	var p := G.player
	match step:
		"lower":
			if p.deck == ship and not free:
				a.label = Lang.t("Шлюпка: нос %d%%, корма %d%%") % [int(ends.x * 100.0), int(ends.y * 100.0)]
				a.bar = (ends.x + ends.y) * 0.5
				a.list.append(Acts.act(Lang.t("Травить нос") if ends.x <= ends.y else Lang.t("Травить корму"), "rope", "saw", 1.0, _pull, true))
		"wait":
			if p.deck == ship:
				a.label = Lang.t("Шлюпка на воде")
				a.list.append(Acts.act(Lang.t("Слезть по талям"), "@down", "", 0.6, _down))
		"caught":
			a.label = Lang.t("Догнали. Что делать?")
			a.list.append(Acts.act(Lang.t("Подняться к ним"), "@up", "", 0.0, _yield))
			a.list.append(Acts.act(Lang.t("Отбиваться"), "@hand", "", 0.0, _refuse))


# --- тали


func _pull() -> void:
	if step != "lower":
		return
	if G.folk.culprit.pal:
		# Вдвоём травят оба конца разом.
		ends = (ends + Vector2.ONE * PULL).min(Vector2.ONE)
	elif ends.x <= ends.y:
		ends.x = minf(1.0, ends.x + PULL)
	else:
		ends.y = minf(1.0, ends.y + PULL)
	G.player.acts._tire(2.0)
	G.snd.any("creak", 3, global_position, -4.0)
	if not noticed and not free:
		for q: Person in _crew():
			var d := q.global_position.distance_to(G.player.global_position)
			var deaf: bool = q.state == "sleep" or q.has_meta("nods")
			if d < EARS and G.rng.randf() < (0.03 if deaf else 0.22):
				_alert(q)
				break
	if ends.x >= 1.0 and ends.y >= 1.0:
		_afloat()


func _crew() -> Array:
	if not trip.is_empty():
		return (G.folk.harbor._men.get(trip.id, []) as Array).filter(func(q: Variant) -> bool: return is_instance_valid(q) and not (q as Person).dead)
	var s := G.folk.culprit.jailer
	return s.mates.map(func(m: Dictionary) -> Person: return s.person(m)).filter(func(q: Variant) -> bool: return q != null) if s else []


## Висит у борта на двух талях, каждый конец на своей высоте.
func _hang() -> void:
	if not is_instance_valid(ship):
		return
	var r := ship.global_basis.x.normalized() * side
	var fw := -ship.global_basis.z.normalized()
	var at := ship.global_position + r * (ship._wide * 0.5 + 1.3)
	var l := G.water.level(at)
	var low := (l if l > -900.0 else ship.global_position.y) + 0.12
	var top := low + clampf(ship._len * 0.14, 1.0, 4.5)
	var a := lerpf(top, low, ends.x)
	var b := lerpf(top, low, ends.y)
	var n := at + fw * 2.4 + Vector3(0, a - at.y, 0)
	var k := at - fw * 2.4 + Vector3(0, b - at.y, 0)
	var z := (k - n).normalized()
	var x := Vector3.UP.cross(z).normalized()
	global_transform = Transform3D(Basis(x, z.cross(x), z), (n + k) * 0.5)


func _afloat() -> void:
	var l := G.water.level(global_position)
	if l < -900.0:
		return
	var fw := -global_basis.z
	boat = Shipwright.spawn("dinghy", Transform3D(Basis(Vector3.UP, atan2(-fw.x, -fw.z)), Vector3(global_position.x, l + 0.15, global_position.z)), 3)
	boat.moored = not trip.get("leg", "stay") in ["out", "home"]
	boat.linear_velocity = ship.linear_velocity
	boat.set_meta("taken", str(ship.folk))
	_hull.visible = false
	G.snd.any("splash", 3, global_position, -2.0)
	step = "wait"
	_t = 0.0
	if G.player.bag.count("paddle") == 0:
		G.player.bag.gain({"id": "paddle", "n": 1})
	G.say(Lang.t("Шлюпка на воде, весло в ней. Слезай по талям"), "ok")
	G.player.acts.dirty = true


func _down() -> void:
	if step != "wait" or not is_instance_valid(boat):
		return
	var p := G.player
	p.velocity = Vector3.ZERO
	p.deck = null
	p.global_position = boat.global_position + Vector3(0, 0.75, 0)
	p.reset_physics_interpolation()
	boat.moored = false
	G.snd.any("creak", 3, p.global_position, -8.0)
	_go()


func _go() -> void:
	step = "off"
	_t = 0.0
	if free:
		_provide()
		return
	if not G.folk.culprit.me.is_empty():
		G.folk.culprit.me.held.loose = true


## Отпустили по-хорошему: еда и вода на два дня.
func _provide() -> void:
	G.player.bag.gain({"id": "bread", "n": 4})
	if G.player.bag.count("waterskin") == 0:
		G.player.bag.gain({"id": "waterskin", "n": 1, "drink": 4})
	G.say(Lang.t("В шлюпке хлеб и бурдюк воды, дня на два. Счастливо"), "ok")
	_part()
	finish()


## За бортом вплавь: шлюпки у него нет, а погоня та же.
func _swim() -> void:
	ends = Vector2.ONE
	_hull.visible = false
	step = "off"
	noticed = true
	_t = 1.1


# --- погоня


func _physics_process(dt: float) -> void:
	if not is_instance_valid(ship) or ship.lost or G.player.dead:
		finish()
		return
	_t += dt
	match step:
		"lower":
			_hang()
			if free:
				ends = ends.move_toward(Vector2.ONE, dt * 0.22)
				if ends == Vector2.ONE:
					_afloat()
			elif G.player.deck != ship and _t > 3.0 and G.player.global_position.distance_to(ship.global_position) > ship._len:
				finish()
		"wait":
			if not is_instance_valid(boat):
				finish()
			elif G.player.deck == boat or G.player.vehicle == boat:
				_go()  # спрыгнул сам
			elif _t > 240.0 or G.player.global_position.distance_to(boat.global_position) > 60.0:
				finish()
		"off":
			_watch(dt)
		"chase":
			_hunt(dt)
		"caught":
			if not is_instance_valid(chaser):
				escaped()  # догнавшей шлюпки больше нет: увели или затонула
			elif _t > 14.0:
				_refuse()
		"home":
			if is_instance_valid(boat):
				_towed(dt)
			if not is_instance_valid(chaser):
				if is_instance_valid(boat):
					boat.held = false
					boat.freeze = false
					boat.moored = true
					boat = null
				finish()


var _line: MeshInstance3D = null


## Пустая шлюпка тянется за догнавшей, носом к ней.
func _towed(dt: float) -> void:
	if not is_instance_valid(chaser) or not is_instance_valid(boat):
		return
	var to := (chaser.global_position - boat.global_position) * Vector3(1, 0, 1)
	if to.length() > 7.0:
		var p := chaser.global_position - to.normalized() * 7.0
		var o := boat.global_position.move_toward(Vector3(p.x, boat.global_position.y, p.z), dt * 6.0)
		var l := G.water.level(o)
		boat.global_transform = Transform3D(Basis(Vector3.UP, lerp_angle(boat.global_rotation.y, atan2(-to.x, -to.z), 1.0 - exp(-dt * 2.0))), Vector3(o.x, l + 0.05 if l > -900.0 else o.y, o.z))
	if _line == null:
		_line = MeshInstance3D.new()
		_line.material_override = G.mat("solid")
		_line.top_level = true
		add_child(_line)
	var u := Shaped.Soup.new()
	var a := chaser.global_position + chaser.global_basis.z * 2.4 + Vector3(0, 0.45, 0)
	Props.bar(u, Vector3.ZERO, boat.global_position - boat.global_basis.z * boat._len * 0.45 + Vector3(0, 0.35, 0) - a, 0.02, 0.02, Shaped.ROPE)
	_line.mesh = Shaped.to_mesh(u)
	_line.global_transform = Transform3D(Basis.IDENTITY, a)


## Ещё не хватились: смотрят с палубы. В темноте и тумане видно недалеко.
func _watch(dt: float) -> void:
	_look -= dt
	if _look > 0.0:
		return
	_look = 1.0
	var d := G.player.global_position.distance_to(ship.global_position)
	if d > LOST * 0.8 or not noticed and d > see() * 1.2:
		escaped()
		return
	if noticed and _t > 1.0:
		_alert(null)
		return
	for q: Person in _crew():
		if q.state == "sleep" or q.has_meta("nods") or G.rng.randf() > 0.16:
			continue
		if d < see():
			_alert(q)
			return


static func see() -> float:
	return lerpf(SIGHT, NIGHT, 1.0 if G.sky.is_night() else 0.0) * lerpf(1.0, 0.35, clampf(G.sky.fog, 0.0, 1.0))


func _alert(q: Person) -> void:
	noticed = true
	if step == "lower":
		G.say(Lang.t("%s: кто там у шлюпки? Стой!") % (q.pname if q else Lang.t("Вахтенный")), "bad")
		if q:
			G.snd.say(q, "no")
		return
	if step != "off":
		return
	step = "chase"
	_t = 0.0
	_shot = HAIL
	G.snd.any("bell", 1, ship.global_position, 0.0)
	G.say(Lang.t("%s: эй, на шлюпке! Назад, или стреляем!") % (q.pname if q else Lang.t("С судна")), "bad")
	squad = _hunters()
	if squad:
		var men := squad.mates.filter(func(m: Dictionary) -> bool: return m.role != "helm" and squad.person(m) != null and squad.court.convoy.duty(m).is_empty()).slice(0, 3)
		if not men.is_empty():
			chaser = Chaser.make(self, squad, men)


## Те, кто сядет во вторую шлюпку: команда судна под видом отряда или бывшие свои.
func _hunters() -> Squad:
	var c := G.folk.culprit
	if trip.is_empty():
		return c.jailer
	if c.firm == null:
		c.firm = Culprit.Company.make(c, trip)
	return c.firm.squad if c.firm else null


func _hunt(dt: float) -> void:
	var p := G.player.global_position
	var d := p.distance_to(ship.global_position)
	var by := chaser.global_position.distance_to(p) if is_instance_valid(chaser) else 1e9
	if by < 3.6:
		step = "caught"
		_t = 0.0
		G.say(Lang.t("Догнали: %s. Поднимайся, без глупостей") % (chaser.men[0].name if not chaser.men.is_empty() else ""), "bad")
		G.player.acts.dirty = true
		return
	if d > LOST or _t > PATIENT or d > see() * 1.4 and by > 45.0:
		escaped()
		return
	_shot -= dt
	if _shot <= 0.0:
		_shot = G.rng.randf_range(5.0, 9.0)
		_fire(p, d)


## Первый выстрел - мимо, для острастки. Дальше метят в шлюпку, но с качки редко попадают.
func _fire(p: Vector3, d: float) -> void:
	_shots += 1
	var warn := _shots < 2
	# Беглец нужен живым: пловца, за которым уже гребут, и раненого не добивают, а пугают - бьют рядом.
	var spare := is_instance_valid(chaser) and (G.player.in_water or G.player.health < 50.0)
	var side := Vector3(G.rng.randf_range(-1, 1), 0, G.rng.randf_range(-1, 1)).normalized()
	var aim := p + side * (G.rng.randf_range(7.0, 11.0) if warn or spare else G.rng.randf_range(0.5, 2.0 + d * 0.05))
	var gun: Build.Piece = null
	for q in ship.parts:
		if q.item != "cannon":
			continue
		var t := ship.global_transform * q.xf
		if (-t.basis.z).dot((aim - t.origin).normalized()) > 0.80:
			gun = q
			break
	if gun and d < GUN and d > 18.0:
		var t := ship.global_transform * gun.xf
		var from := t * Mate.MOUTH
		G.snd.at("boom", from, 6.0)
		Fx.dust(from, 2.2, Color("d8d4cc"))
		Shot.fire(from, _lob(from, aim, 62.0), "ball", 60.0, null)
	elif d < BOW:
		var men := _crew().filter(func(q: Person) -> bool: return q.state != "sleep" and not (q.brain is Mate and (q.brain as Mate).shore))
		if men.is_empty():
			return
		var q: Person = men[G.rng.randi() % men.size()]
		var from := q.global_position + Vector3(0, 1.45, 0) + (aim - q.global_position).normalized() * 0.7
		G.snd.at("bow", from, 0.0)
		Shot.fire(from, _lob(from, aim, 34.0), "arrow", 11.0, q)
	elif not warn:
		return
	if warn:
		G.say(Lang.t("Стреляют! Первый - мимо, для острастки"), "bad")


## Навесом, чтобы долетело.
static func _lob(a: Vector3, b: Vector3, sp: float) -> Vector3:
	var d := (b - a) * Vector3(1, 0, 1)
	var x := d.length()
	var y := b.y - a.y
	var q := sp * sp * sp * sp - 9.8 * (9.8 * x * x + 2.0 * y * sp * sp)
	var k := atan((sp * sp - sqrt(maxf(0.0, q))) / maxf(9.8 * x, 0.01))
	return (d.normalized() * cos(k) + Vector3.UP * sin(k)) * sp


# --- чем кончилось


## Сдался: пересаживают к себе и везут на судно.
func _yield() -> void:
	if step != "caught" or not is_instance_valid(chaser):
		return
	step = "home"
	if G.player.vehicle:
		G.player.leave_vehicle()
	G.player.deck = null
	if is_instance_valid(boat):
		# Берут на буксир: пустая идёт следом на верёвке и останется стоять у судна.
		boat.folk = str(ship.folk)
		boat.freeze = true
		boat.held = true
	chaser.take_him()


## Не сдаётся: бьют вёслами, шлюпку топят, а потом вылавливают.
func _refuse() -> void:
	if step != "caught":
		return
	_no += 1
	G.snd.any("thud", 1, G.player.global_position)
	G.player.shake(0.6)
	if G.player.health > 20.0:
		G.player.hurt(minf(12.0, G.player.health - 14.0), Lang.t("ударили веслом"))
	if _no < 2:
		G.say(Lang.t("%s: в последний раз говорю, поднимайся!") % (chaser.men[0].name if is_instance_valid(chaser) and not chaser.men.is_empty() else ""), "bad")
		_t = 0.0
		if G.rng.randf() < 0.35:
			step = "chase"  # оттолкнулся веслом и ушёл на длину корпуса
			_shot = 4.0
			if is_instance_valid(boat):
				boat.linear_velocity += (boat.global_position - chaser.global_position).normalized() * 4.0
		return
	G.say(Lang.t("Шлюпку проломили, тебя выловили из воды"), "bad")
	_yield()


## Чейзер поднял его на борт.
func delivered() -> void:
	var c := G.folk.culprit
	var s := squad
	var t := trip
	finish(false)
	if s == null:
		return
	if not c.me.is_empty():
		c.me.held.erase("loose")
		c.me.held.erase("wet")
		var r := s.court.convoy.of(c.me)
		if r == null:
			s.court.convoy.start(c.me)
			r = s.court.convoy.of(c.me)
		Convoy.harsher(c.me.held)
		c.me.held.how = s.court.how(c.me)
		s.court.convoy._step(r, "lead")
		c.retaken()
	elif not t.is_empty():
		Brig.take_player(s, "steal", "sit", 3)


## Отстали. Угон шлюпки и побег разнесёт молва.
func escaped() -> void:
	var c := G.folk.culprit
	var home: Dictionary = G.folk.villages.get(ship.folk, {}) if is_instance_valid(ship) else {}
	G.say(Lang.t("Отстали. Шлюпка теперь твоя, но о ней ещё услышат"), "ok")
	if not home.is_empty():
		home.rep = int(home.rep) - 4
		c._rumour(home, "steal", 8, c.at if c.at != "" else Culprit.key(trip) if not trip.is_empty() else "own")
	if not c.me.is_empty():
		c.me.held.over = "gone"
		c.me.held.step = "over"
	else:
		_part()
	finish()


## Больше он не в команде.
func _part() -> void:
	if not trip.is_empty():
		trip.hired = false
		trip.lift = false


func finish(back := true) -> void:
	if now == self:
		now = null
	if back and is_instance_valid(chaser):
		chaser.turn_back()
	queue_free()


## Держит ли погоня игрока на прицеле: пока она идёт, конвой сам ничего не решает.
static func on() -> bool:
	return now != null and is_instance_valid(now) and now.step in ["off", "chase", "caught", "home"]


## Вторая шлюпка с гребцами: догоняет, а с добычей идёт обратно к судну.
class Chaser extends Lighter:
	var run: Breakaway = null
	var _hunts := true

	static func make(of: Breakaway, q: Squad, who: Array) -> Chaser:
		var b := Chaser.new()
		b.run = of
		b.s = q
		b.men = who
		b.land = G.player.global_position
		b.slot = 2
		b._dress(null)
		G.folk.add_child(b)
		b.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		for m: Dictionary in who:
			var p := q.person(m)
			q._free(p)
			p._get_up()
			var k := p.brain as Mate
			k.shore = true
			k.ship = null
			k.post = {}
			k._goal = {}
		q.boats.append(b)
		return b

	func _physics_process(dt: float) -> void:
		if not _hunts or not is_instance_valid(s.vessel) or s.vessel.lost:
			super(dt)
			return
		_t += dt
		for i in _oars.size():
			_oars[i].active = _step == "row" and i * 2 < men.size()
		if _step == "lower":
			_put(_side(1.0 - smoothstep(0.0, HANG, _t)), s.vessel.global_rotation.y)
			if _t > HANG:
				_step = "row"
				_t = 0.0
				G.snd.any("splash", 3, global_position, -4.0)
			return
		land = G.player.global_position
		if global_position.distance_to(land) > 2.6:
			_way = [land]
			_move(land, dt * 1.15)

	func take_him() -> void:
		_hunts = false
		me = true
		_take_me()
		_go("home", _side(0.0))

	func turn_back() -> void:
		if not _hunts:
			return
		_hunts = false
		me = false
		_go("home", _side(0.0))

	func _aboard() -> void:
		var had := me
		super()
		if had and is_instance_valid(run):
			run.delivered()
