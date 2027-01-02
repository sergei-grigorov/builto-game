class_name Mate
extends Brain
## Спутник: выполняет поручение, прерываясь на еду, отдых и сон. На судне стоит на своём посту.

var m: Dictionary
var s: Squad
var leave := false
var ship: Vehicle = null
var post: Dictionary = {}  # место на судне: {at, yaw}
var _wait := 0.0
var _ember := 0.0  # когда снова глянуть, не горит ли брошенный огонь
var _rest := 0.0
var _think := 0.0
var _shot := 0.0
var _fix := 0.0
var _job := 0.0
var feeds := false  # повар оставил пост: людям нечего есть, см. Victual
var feeds_at := 0
var _out_t := 0.0  # уходит на околицу: когда проверить, как далеко ушёл
var _out_d := -1.0
var _out_a := 0.0
var stride := 0.0  # с какой скоростью идёт по судну
var _goal: Dictionary = {}  # куда идёт по судну: {at, yaw}
var _path: Array = []
var _meal := 0.0  # сколько ещё сидит за столом
var _dish: Node3D = null
var _menu := "stew"  # что сегодня на обед
var _setup := 0.0
var _haste := 0.0  # позвали: бежит, не отвлекаясь на еду, сон и привал
var _calm := 0.0  # только что пришёл на зов: сам на промысел не отпрашивается
var _far := 0.0  # насколько близко уже подошёл
var _late := 0.0  # сколько топчется, не приближаясь
var shore := false  # сошёл на берег за припасами
var high: Dictionary = {}  # стоит на строительных лесах: {rid, lv, y, t}, см. Scaffold, а с пометкой in - внутри корпуса, см. Inboard
var _woke := false
var chore: Dictionary = {}  # борется за судно: мешок, ведро, качели, см. Repair
var ask := 0.0
var ask_strip := 0.0  # то же для разборки судна: общий счёт весь забирал бы ремонт
var duty: Dictionary = {}  # занят припасом на палубе, см. Magazine
var duty_t := randf() * 1.6  # у каждого свой черёд: вся команда разом искала бы дело в одном кадре
var keep: Dictionary = {}  # был рядовым и доделывает начатое: {at, yaw, pose, duty, til}, см. Deckhands
var down := 0.0  # сбило с ног: сколько ещё лежит
var visit: Dictionary = {}  # идёт к игроку через двери и трапы: см. Knock
var _mart := 10.0
var haul: Lading.Hand = null  # на погрузке: у груза, на канате или с ношей (Refit)
var boat: Node3D = null  # шлюпка, в которой сейчас сидит: опора и место, что едет вместе с ним, см. Person.craft
var trip: Trip = null  # идёт дорожкой: в дверь, по лестнице, вниз с крыши
var road := PackedVector3Array()  # углы домов, мимо которых идёт: см. Cabin.lead
var road_to := Vector3.INF
var road_t := 0.0
var ferry: Ferry = null  # гребёт на грузовой лодке, см. Freight
var door_at := Vector3.INF  # своя комната в родной деревне, см. Lodger
var gate: Dictionary = {}
var door_t := 0.0
var walked := 0.0
var local := false  # здешний: есть где ночевать без отряда
var local_at := 0
var stow: Freight.Stower = null  # носит груз между палубой и трюмом


func _init() -> void:
	polite = true


## Позвали: проснуться, встать и бежать.
func hail(q: Person) -> void:
	_haste = 90.0
	_calm = 120.0
	_rest = 0.0
	_wait = 0.0
	_far = 1e9
	_late = 0.0
	if not board.is_empty():
		s.feast.leave(self, q)
	m.erase("wait")
	q.lodging = null
	if q.state in ["sleep", "sit"]:
		q.state = "idle"


func label(q: Person) -> String:
	if s.host:
		return s.host.label(q, m) + (", " + Lang.t("спит") if q.state == "sleep" else "")
	var t: String = "%s, %s" % [Squad.TRADES.get(m.get("trade", ""), Lang.t("спутник")), Workshop.note(s, m) if m.job == "craft" else Rowers.word(s, m) if m.job == "cutter" else Squad.JOBS.get(m.job, "")]
	var aid := Aide.word(s.agenda, m)
	if aid != "":
		t += ", " + aid
	if s.sea:
		t = Squad.ROLES[m.role] + (Lang.t(", на берегу за припасами") if shore else "")
	if not chore.is_empty():
		t += ", " + Repair.word(chore)
	elif not duty.is_empty():
		t += ", " + str(Magazine.DOES.get(str(duty.k), ""))
	if m.get("out", false):
		t = Lang.t("выгнан, ждёт землю")
	if m.get("chief", false):
		t = Lang.t("старший") + ", " + t
	if m.has("held"):
		return "%s, %s" % [m.name, Court.word(m)]
	if G.folk.choir.singing(q):
		t += ", " + G.folk.choir.word(q)
	if Exodus.is_sore(m):
		t += Lang.t(", обижен")
	elif float(m.get("stale", 0.0)) >= 0.45:
		t += Lang.t(", недоволен")
	if m.has("abed"):
		t = Lang.t("ночует у себя дома")
	if m.get("away", false):
		t = Lang.t("идёт в деревню рассказать, что видел")
	var far := s.trips.trip(m) if m.has("haul_away") else {}
	if not far.is_empty():
		t = Lang.t("несёт брёвна из дальнего леса") if far.stage == "back" else Lang.t("идёт в дальний лес") if far.stage == "out" else Lang.t("рубит дальний лес")
	if m.has("foray"):
		t = Lang.t("на деле")
	if m.get("weak", false):
		t += Lang.t(", голоден")
	elif str(m.get("lack", "")) != "":
		t += Lang.t(", кончилось: %s") % Lang.low(Items.title(m.lack))
	if m.get("wait", false):
		t = Lang.t("ждёт на околице")
	elif m.has("thief"):
		t += Lang.t(", бывший сиделец")
	if _rest > 0.0:
		t = Lang.t("отдыхает")
	if not board.is_empty():
		t = Lang.t("ест за общим столом")
	if q.state == "sleep":
		t = Lang.t("спит")
	return "%s, %s" % [m.name, t]


func options(a: Acts, q: Person) -> bool:
	if s.host:
		return s.host.options(a, q, m)
	if m.has("tell"):
		a.list.append(Acts.act(Lang.t("Уговорить молчать: 15 монет"), "coin", "put", 0.6, func() -> void:
			if G.player.bag.take("coin", 15):
				G.folk.gossip.hush(m, q)
			else:
				G.say(Lang.t("Не хватает монет: нужно %d") % 15, "bad")))
	a.list.append(Acts.act(Lang.t("Поручить"), "@talk", "", 0.0, func() -> void: G.hud.open("squad", q)))
	Rowers.offer(a, s, m)
	s.halt.options(a)
	s.breaker.options(a)
	s.court.options(a, m)
	if m.has("held"):
		return true
	if (not s.sea or s.ashore) and s.yard.at != Vector3.INF and s.yard.at.distance_to(q.global_position) < 60.0:
		a.list.append(Acts.act(Lang.t("Постройка судна"), "helm", "", 0.0, func() -> void: G.hud.open("ship", s)))
	a.list.append(Acts.act(Lang.t("Сделай вещь..."), "hammer_stone", "", 0.0, func() -> void: G.hud.open("order", {"s": s, "who": [m]})))
	return true


var mourn: Farewell.Hand = null  # хоронит товарища, см. Burial
var ours := false  # погиб своим: хоронить отряду


const SLAP := 0.25  # суток помнит первый удар


func hurt(q: Person, who: Node3D) -> void:
	if mourn and is_instance_valid(mourn.rite):
		mourn.rite.halt("ударили")
	if q.hp <= 0.0 and who != G.player:
		ours = true
		s.mates.erase(m)
		if not who is Creature:
			if s.host == null:
				G.say((Lang.t("%s погибла") if q.woman else Lang.t("%s погиб")) % m.name, "bad")
			return
		if s.host == null:
			G.say(Lang.t("%s погиб в бою со зверем") % m.name if not q.woman else Lang.t("%s погибла от зверя") % m.name, "bad")
		return
	if s.host:
		if who == G.player:
			s.host.hurt(q, m)
		return
	if who == G.player and s.court.mutiny.struck(q, m):
		return
	if who == G.player and not leave and G.sky.time - float(m.get("slap", -9.0)) > SLAP:
		# Первый удар - может, и нечаянно: крикнет, но не уйдёт. Ударил ещё раз - уже нарочно.
		m.slap = G.sky.time
		s.court.feel(Lang.t("зацепил своего"), -0.05, 1.0)
		G.say(Lang.t("%s: эй, ты чего? Ещё раз - и я ухожу") % m.name, "bad")
		G.snd.say(q, "no")
		return
	if who == G.player and not leave:
		s.mates.erase(m)
		G.say(Lang.t("%s бросает твой отряд") % m.name, "bad")
		q.index = Kin.enter(q.village, m)
		leave = true
		s.court.hit_own()


func drive(q: Person, dt: float) -> Array:
	boat = null
	if mourn and not (mourn.rite is Burial.Deck):
		if not is_instance_valid(mourn.rite) or mourn.rite.is_queued_for_deletion() or mourn.rite.stage == "lie":
			mourn = null
			q.poles = 0
		else:
			mourn.task = ""
			mourn.tool = ""
			mourn.bound = Vector3.INF
			var go := mourn.rite.lead(mourn.part, mourn, q, dt)
			task = mourn.task
			tool = mourn.tool
			bound = mourn.bound
			q.state = "work" if task != "" and float(go[1]) <= 0.0 else "walk" if float(go[1]) > 0.0 else "idle"
			return go
	if haul != null:
		if haul.go(dt):
			return [Vector3.INF, 0.0]
		haul = null
	if trip:
		if not trip.go(q, dt):
			return [Vector3.INF, 0.0]
		trip = null
		came = led
	var o := _drive(q, dt)
	if s.cabins.houses.is_empty() or o[0] == Vector3.INF or o[0] == Vector3.ZERO or trip:
		return o
	# Между делом и человеком дом: в дверь, из двери или в обход.
	var to := _aim(q)
	if to == Vector3.INF:
		return o
	var p := s.cabins.lead(q, self, to)
	if trip:
		return [Vector3.INF, 0.0]
	return [Brain.to(q, p).normalized(), o[1]] if p != to or road.size() > 1 else o


## Куда сейчас идёт: место шага, кровать, игрок или пост.
func _aim(q: Person) -> Vector3:
	if G.folk.report.walks(m):
		return G.player.global_position
	if not q._steps.is_empty():
		return q._steps[0].go if not q._on else Vector3.INF
	if _bed_at != Vector3.INF:
		return _bed_at
	if m.job == "follow":
		return G.player.global_position
	if m.job == "guard" or m.job == "own" and m.has("walk"):
		return G.vec(m.get("walk", m.get("post", G.arr(q.global_position))))
	return G.vec(m.post) if m.job == "stay" else Vector3.INF


var _bed_at := Vector3.INF  # к какой кровати идёт
var led := Vector3.INF  # к какому месту в доме ведёт дорожка
var came := Vector3.INF  # к какому по ней пришёл: ближе мебель не пускает


var gang: Dictionary = {}  # идёт по сходням: {ship, on - на борт, p - где сходни касаются берега}


## По сходням: сперва ногами к их началу, потом по доске на палубу или с палубы.
func _gangway(q: Person, dt: float) -> Array:
	var v: Variant = gang.ship
	if not is_instance_valid(v):
		gang = {}
		q.collision_layer = G.LAYER_BODY
		return [Vector3.ZERO, 0.0]
	var foot: Vector3 = gang.p
	if gang.on and not gang.has("up"):
		var d := Brain.to(q, foot)
		if d.length() < 5.0:
			gang.near = float(gang.get("near", 0.0)) + dt
		if d.length() > (1.6 if float(gang.get("near", 0.0)) < 6.0 else 2.8):
			q.state = "walk"
			bound = foot  # дорогу к доске ищут в обход, а не упираются в борт или кучу
			return [d.normalized(), 2.6]
		gang.up = true
	var to_ship := v as Vehicle
	if not gang.has("way"):
		# Через планширь, а не сквозь борт: доска лежит на нём.
		var f := to_ship.global_transform.affine_inverse() * foot
		var side := signf(f.x) if f.x != 0.0 else 1.0
		var z := clampf(f.z, -to_ship._len * 0.3, to_ship._len * 0.3)
		var over := Vector3(side * to_ship._wide * 0.48, Freight.brim(to_ship, z) + 0.06, z)
		gang.way = [over, Mate.on_deck(to_ship, Vector3(side * to_ship._wide * 0.25, 0, z + (int(m.index) % 5 - 2) * 0.5))] if gang.on else [over, f]
	var way: Array = gang.way
	var to: Vector3 = to_ship.global_transform * (way[0] as Vector3)
	var go := to - q.global_position
	q.collision_layer = 0
	q.velocity = Vector3.ZERO
	q.state = "walk"
	stride = 1.5
	if G.flat(go).length() > 0.05:
		q._yaw = lerp_angle(q._yaw, atan2(-go.x, -go.z), 1.0 - exp(-dt * 8.0))
	q.global_position += go.limit_length(1.5 * dt)
	if go.length() < 0.25:
		way.pop_front()
		if way.is_empty():
			shore = not gang.on
			ship = to_ship if gang.on else null
			post = {}
			gang = {}
			if shore:
				q.collision_layer = G.LAYER_BODY
				m.at = G.arr(q.global_position)
	return [Vector3.INF, 0.0]  # ведут по доске: столкновения с бортом сюда не вмешиваются


func _drive(q: Person, dt: float) -> Array:
	tool = ""
	task = ""
	_bed_at = Vector3.INF
	if q.hearth != Vector3.INF and not Lodger.stays(self, q):
		return Lodger.out(self, q)
	if leave:
		var home: Vector3 = q.village.p
		var v := Brain.to(q, home)
		if v.length() < 12.0 or q.global_position.distance_to(G.player.global_position) > 60.0:
			ghost = true
			done = true
		return [v.normalized(), 1.8]
	if not gang.is_empty():
		return _gangway(q, dt)
	if is_instance_valid(ferry):
		return ferry.hand(q, maxi(0, ferry._mates.find(m)), dt)
	if shore:
		for l in s.boats:
			var a := l.seat(m)
			if not a.is_empty():
				if Boarding.join(q, a[0], l, s.vessel if is_instance_valid(s.vessel) else null):
					return [Vector3.INF, 0.0]
				boat = l
				q.global_position = a[0]
				q._yaw = float(a[1])
				q.velocity = Vector3.ZERO
				q.collision_layer = 0
				q.state = str(a[3]) if a.size() > 3 else "sit"  # кому не хватило банки, держится за борт
				task = "row" if a[2] else ""
				return [Vector3.INF, 0.0]
			if l._step == "board" and m in l.men:
				q.collision_layer = G.LAYER_BODY
				if Lighter._wets(q):
					var with := q._follow(dt)
					return [with, 2.0 if with != Vector3.ZERO else 0.0]
				var v := Brain.to(q, l.global_position)
				q.state = "walk" if v.length() > 2.6 else "idle"
				return [v.normalized(), 3.4 if v.length() > 2.6 else 0.0]
	if not _woke:
		_woke = true
		if not G.build.keels.is_empty() and high.is_empty():
			Inboard.recall(self, q)
	if not high.is_empty():
		var down := Scaffold.tend(self, q, dt)
		if not down.is_empty():
			return down
	if not s.rowers.men.is_empty():
		var a := s.rowers.drive(self, q, dt)
		if not a.is_empty():
			return a
	for r in s.convoy:
		if not r.men.is_empty():
			var a := r.drive(self, q, dt)
			if not a.is_empty():
				return a
	if s.afloat and m.job == "follow":
		var a := s.seat(m, dt)
		if not a.is_empty():
			if Boarding.join(q, a[0], s._fleet[s.mates.find(m) / 4]):
				return [Vector3.INF, 0.0]
			q.global_position = a[0]
			q._yaw = float(a[1])
			q.velocity = Vector3.ZERO
			q.collision_layer = 0
			q.state = "sit"
			task = "row" if s.mates.find(m) % 4 < 2 else ""
			return [Vector3.INF, 0.0]
	if is_instance_valid(s.tug):
		var a := s.tug.seat(m)
		if not a.is_empty() and q._steps.is_empty():
			return Haulers.stand(self, q, a)
	if s.sea and not shore and is_instance_valid(ship) and not ship.lost and not ship.sunk:
		return _aboard(q, dt)
	ship = null
	afoot = true
	var duel := G.folk.grudge.stand_by(self, q, dt)
	if not duel.is_empty():
		return duel
	var guard := s.court.drive(self, q, dt)
	if not guard.is_empty():
		return guard
	bound = Vector3.INF
	if m.has("foray") and s.foray.on():
		return s.foray.drive(self, q, dt)
	var fair := s.trade.drive(self, q, dt)
	if not fair.is_empty():
		return fair
	if q._steps.is_empty() or not shore and not q._steps[0].has("ride"):
		var word := G.folk.report.march(self, q)
		if not word.is_empty():
			return word
	var job := "own" if s.victual.calls(self, q) else str(m.job)  # повару накормить своих важнее поста
	if _beg > 0.0 and q._steps.is_empty() and not q.state in ["sleep"]:
		if q.state == "sit":
			q._get_up()
		return _to_bag(q, dt)
	if m.has("halt") and s.halt.on():
		return s.halt.drive(self, q, dt)
	if not q._steps.is_empty() and q._steps[0].has("ride") or shore and not q._steps.is_empty() and job == "follow":
		# В шлюпке между судном и берегом.
		var f := q._follow(dt)
		return [f, 2.1 if f != Vector3.ZERO else 0.0]
	_calm -= dt
	if job == "follow" and _haste > 0.0:
		return _run(q, dt)
	_haste = 0.0
	var table := s.feast.drive(self, q, dt)
	if not table.is_empty():
		return table
	if not q._on and not q._load.visible and G.sky.time - float(m.fed) > s.meal() * (1.6 if job != "guard" and s.feast.waits() and s.feast.near(q) else 1.0) and _peckish(dt):
		_eat(q)  # сперва донесёт или доделает: с доской на плече за еду не садятся
	if not s.gifts.is_empty() and q._steps.is_empty():
		q._steps.assign(Workshop.bring(s, q))
		q._on = false
		q._left = 0.0
	if not q._steps.is_empty() and q._steps[0].has("gift"):
		var by := q._follow(dt)
		return [by, 2.4 if by != Vector3.ZERO else 0.0]
	if job == "follow" and not q._steps.is_empty():
		var go := q._follow(dt)
		return [go, 2.6 if go != Vector3.ZERO else 0.0]
	_mart -= dt
	if _mart < 0.0:
		_mart = 25.0
		if s.host == null and _rest <= 0.0 and q._steps.is_empty() and job != "guard":
			G.folk.shops.mate_buys(s, m, q)  # лавка рядом: купить поесть или чего не хватает
	if job == "follow" and _rest <= 0.0 and _calm <= 0.0 and G.sky.time - float(m.fed) > Squad.MEAL * 1.4 and G.sky.hour() > 6.0 and G.sky.hour() < 20.0 and _alone():
		q._steps = s.forage(q)
		q._on = false
		q._left = 0.0
	if late() and job != "guard" and not (job == "follow" and s.halt.marching()):
		if not s.camp.is_empty() and job != "follow" and G.folk.defend.on_watch(s, m) and G.flat(q.global_position - (s.camp.at as Vector3)).length() < 45.0:
			s._free(q)
			if q.state in ["sleep", "sit"]:
				q.lodging = null
			return G.folk.defend.patrol(self, q, s.camp.at)
		return _night(q, dt)
	s.den = Vector3.INF
	_toss = 0.0
	_nap = 0.0
	_tries = 0
	_near_bed = INF
	_near_road = INF
	if _rest > 0.0:
		_rest -= dt
		q.state = "sit"
		return [Vector3.ZERO, 0.0]
	if q.state in ["sit", "sleep"] and not Folk.storm():
		q.state = "idle"  # ночь или привал позади: встаёт сам, есть дело или нет, рядом игрок или далеко
	m.erase("wait")
	if job == "follow" and m.has("barred"):
		# Туда, где сидел, его не пускают: ждёт на околице.
		var home: Dictionary = G.folk.villages.get(m.barred, {})
		if not home.is_empty() and G.flat(home.p).distance_to(G.flat(G.player.global_position)) < 44.0:
			m.wait = true
			var from: Vector3 = (q.global_position - home.p) * Vector3(1, 0, 1)
			_out_t -= dt
			if _out_t < 0.0:
				# Упёрся в дом или ограду - обходит, а с глаз долой и вовсе сразу на месте.
				if _out_d >= 0.0 and from.length() < minf(_out_d + 2.0, 45.0):
					_out_a += 0.8
					var to_: Vector3 = home.p + from.normalized().rotated(Vector3.UP, _out_a) * 49.0
					to_.y = G.world.top(to_.x, to_.z)
					if Exodus.land(to_.x, to_.z) and Rim.leap(q.global_position, to_):
						q.global_position = to_ + Vector3(0, 0.3, 0)
						q.reset_physics_interpolation()
						from = (to_ - home.p) * Vector3(1, 0, 1)
						_out_a = 0.0
				else:
					_out_a = 0.0
				_out_d = from.length()
				_out_t = 3.0
			var edge: Vector3 = home.p + from.normalized().rotated(Vector3.UP, _out_a) * 49.0
			var v := Brain.to(q, edge)
			q.state = "walk" if v.length() > 2.5 else "idle"
			return [v.normalized(), 3.0 if v.length() > 2.5 else 0.0]
	if not q._steps.is_empty() and q._steps[0].has("embers"):
		var out := q._follow(dt)
		return [out, 2.1 if out != Vector3.ZERO else 0.0]
	if q._steps.is_empty() and not Folk.storm() and not s._aboard(q):
		_ember -= dt
		if _ember < 0.0:
			_ember = 2.0
			var left := Kitchen.embers(q, s)  # огонь после готовки брошен: заливает любой, хоть сторож
			if not left.is_empty():
				q._steps = left
				q._on = false
				q._left = 0.0
				return [Vector3.ZERO, 0.0]
	if job == "follow":
		return _follow(q)
	if job == "stay":
		if not m.has("post"):
			m.post = G.arr(q.global_position)  # места не назначали: ждёт там, где закончил дело
		var v := Brain.to(q, G.vec(m.post))
		q.state = "walk" if v.length() > 1.5 else "idle"
		return [v.normalized(), 1.8 if v.length() > 1.5 else 0.0]
	if job == "guard" or job == "own" and (m.role if s.sea else m.get("trade", "")) == "guard":
		return _guard(q, dt)
	if Folk.storm():
		# Грозу пережидают под навесом шалаша.
		var b := s.bed_of(m) if not s.camp.is_empty() or s.cabins.lives() else null
		if b:
			s._free(q)
			return _to_bed(q, b, "sit")
		var n: Variant = s.cabins.nook(m)
		if n != null:
			s._free(q)
			return _to_floor(q, n, "sit")
		return _pitch_on(q, dt)
	if q._steps.is_empty():
		_wait -= dt
		if _wait <= 0.0:
			if float(m.tired) > 14.0:
				m.tired = 0.0
				_rest = 14.0  # присел передохнуть
				return [Vector3.ZERO, 0.0]
			_wait = 0.7 if job in ["house", "furnish"] else 2.5
			var idle := _wait
			# Лагерь переехал, а он ещё на старом месте: сперва к своим, а не за каждой веткой по дороге.
			var away := job == "own" and not s.sea and not s.camp.is_empty() and not s.over.holds(q) and G.flat(q.global_position - (s.camp.at as Vector3)).length() > 60.0
			var gone := m.has("haul_away")  # за лесом: котёл и лагерь без него
			var at := Time.get_ticks_usec()
			if not gone and m.job != "own":
				q._steps = s.victual.duty(q)
				at = _mull(q, at, "еда")
				if feeds and q._steps.is_empty():
					feeds = false
					return [Vector3.ZERO, 0.0]
			if q._steps.is_empty():
				q._steps = [] if gone or s.post.has(m) else _to_camp() if away else Fare.camp(s, q)
				at = _mull(q, at, "припасы")
			if q._steps.is_empty() and not gone:
				q._steps = s._camp_step(q)
				at = _mull(q, at, "лагерь")
			if q._steps.is_empty() and not gone and not s.post.has(m):
				q._steps = s.feast.build(q)
				at = _mull(q, at, "стол")
			if q._steps.is_empty():
				q._steps = s.agenda.work(q, job)
				at = _mull(q, at, "дело")
			if q._steps.is_empty() and not gone and job == "own" and not s.sea and not s.camp.is_empty() and G.flat(q.global_position - (s.camp.at as Vector3)).length() > 24.0:
				q._steps = _to_camp()  # дел нет, а лагерь уже в другом месте: идёт к своим, а не стоит на старом кострище
			_wait = minf(idle, 0.7) if not q._steps.is_empty() else idle  # кончил одно - берётся за следующее, а не стоит
			# Устают от дела, а не от безделья: иначе свободный полдня «отдыхает».
			m.tired = maxf(0.0, float(m.tired) + (1.0 if not q._steps.is_empty() else -1.0))
			q._on = false
			q._left = 0.0
		return [Vector3.ZERO, 0.0]
	# Обиженный за своих работает вполсилы.
	var d := q._follow(dt * Squad.zeal(m))
	return [d, _tempo(q, d.length()) if d != Vector3.ZERO else 0.0]


## Долго выбирал, за что взяться: в замер и в журнал проверок идёт, на чём задумался.
func _mull(q: Person, since: int, what: String) -> int:
	var now := Time.get_ticks_usec()
	if now - since > 30000:
		var said := "долгий выбор: %s, %s, %s -> %s, %d мс" % [what, str(m.job), m.get("trade", ""), str(q._steps[0].do) if not q._steps.is_empty() else "ничего", (now - since) / 1000]
		Laps.made(StringName(said))
		if G.game.auto:
			print("    ", said)
	return now


const LADEN := 1.8  # м/с, быстрый шаг с ношей
const LIGHT := 2.1  # и налегке
const TROT := 3.1  # а за новой ношей - трусцой
const BULKY: Array[String] = ["log", "stone", "block", "cannon", "beast", "carcass"]  # с этим не разбежишься


## Каким шагом идут по делу. На большой стройке на ходьбу уходило больше половины дня, вот её и не растягивают.
func _tempo(q: Person, far: float) -> float:
	if q._load.visible:
		var what := str(q._steps[0].get("carry", "")) if not q._steps.is_empty() else ""
		return 1.4 if what in BULKY or what.begins_with("log") or s.sea else LADEN
	return TROT if far > 6.0 and not s.sea and not q._steps.is_empty() else LIGHT


## Гроза, а крыши нет: ставят шалаши и под дождём, а не мокнут стоя, пока она не кончится. Прочие дела ждут.
func _pitch_on(q: Person, dt: float) -> Array:
	if str(m.job) != "own" or s.sea or s.camp.is_empty() or s.camp.get("slung", false) or m.has("haul_away"):
		return [Vector3.ZERO, 0.0]
	if not q._steps.is_empty() and not (q._steps[-1].has("lair") or q._steps[-1].has("tent") or q._steps[-1].has("to_camp")):
		s._free(q)
	if q._steps.is_empty():
		_wait -= dt
		if _wait > 0.0:
			return [Vector3.ZERO, 0.0]
		_wait = 2.5
		q._steps = _to_camp() if not s.over.holds(q) and G.flat(q.global_position - (s.camp.at as Vector3)).length() > 60.0 else s._camp_step(q)
		q._on = false
		q._left = 0.0
		return [Vector3.ZERO, 0.0]
	var d := q._follow(dt * Squad.zeal(m))
	return [d, _tempo(q, d.length()) if d != Vector3.ZERO else 0.0]


func _to_camp() -> Array[Dictionary]:
	return [{"go": (s.camp.at as Vector3) + Vector3(2.6, 0, 2.2), "r": 3.0, "do": "wait", "t": 1.0, "carry": "", "wait": 240.0, "to_camp": true, "fn": Callable()}]


## Бежит на зов. Донёс начатое - и напрямик к игроку, в обход стен и судов; совсем застрял с глаз долой - выходит с другой стороны.
func _run(q: Person, dt: float) -> Array:
	if not q._steps.is_empty() and not q._steps[0].has("last"):
		s._free(q)
	if not q._steps.is_empty():
		var go := q._follow(dt)
		return [go, 2.8 if go != Vector3.ZERO else 0.0]
	_haste -= dt
	var me := G.player.global_position
	var v := Brain.to(q, me)
	var d := v.length()
	if d < 3.2 and absf(me.y - q.global_position.y) < 3.0:
		_haste = 0.0
		q.wave()
		return [Vector3.ZERO, 0.0]
	_late += dt
	if d < _far - 1.0:
		_far = d
		_late = 0.0
	elif d > _far + 3.0:
		_far = d  # игрок сам уходит
	if _late > 7.0 and d > 7.0 and not Brain.seen(q.global_position + Vector3(0, 1, 0), Rim.MAN):
		s._warp(q)
		_far = 1e9
		_late = 0.0
	q.state = "walk"
	return [v, 5.2 if d > 6.0 else 3.4]  # обход домов, судов и штабелей - в Person._bypass


## За добычей ходят по одному, остальные ждут.
func _alone() -> bool:
	return not s.mates.any(func(o: Dictionary) -> bool:
		var p := s.person(o)
		return p != null and not is_same(o, m) and not p._steps.is_empty())


func busy(q: Person) -> bool:
	return not q._steps.is_empty()


var _turn := 0.0  # на сколько сдвинуто место у игрока, чтобы не стоять в воде
var _bank_t := 0
var _soaked := false


func _follow(q: Person) -> Array:
	var me := G.player
	var i := s.mates.find(m)
	var by := Basis(Vector3.UP, me.yaw) * Vector3((i % 3 - 1) * 1.5, 0, 2.4 + (i / 3) * 1.4)
	if Time.get_ticks_msec() > _bank_t:
		# Игрок стоит у кромки спиной к воде: за спиной у него глубоко, встают сбоку или перед ним, где сухо.
		_bank_t = Time.get_ticks_msec() + 700
		_turn = 0.0
		_soaked = false
		if Seaway.depth(me.global_position) < 0.8:
			var low := Seaway.depth(me.global_position + by)
			if low > 0.4:
				for a: float in [0.8, -0.8, 1.6, -1.6, 2.4, -2.4, PI]:
					var deep := Seaway.depth(me.global_position + by.rotated(Vector3.UP, a))
					if deep < low - 0.1:
						_turn = a
						low = deep
					if low < 0.2:
						break
			# Сухого места рядом нет, игрок и сам в воде: встают хотя бы там, где мельче, а не по горло.
			var mine := Seaway.depth(q.global_position)
			_soaked = mine > 0.4 and mine > low + 0.2
	var goal := me.global_position + by.rotated(Vector3.UP, _turn)
	var v := Brain.to(q, goal)
	var d := q.global_position.distance_to(me.global_position)
	if d < 3.4 and G.flat(me.velocity).length() < 0.5 and not _soaked or v.length() < 0.6:
		q.state = "idle" if q.state == "walk" else q.state
		return [Vector3.ZERO, 0.0]
	q.state = "walk"
	return [v.normalized(), 1.7 if d < 5.0 else 3.4 if d < 12.0 else 4.8]


## Поесть: из запаса отряда, потом из рюкзака игрока.
func _eat(q: Person) -> void:
	var sea: Vehicle = s.vessel if s.sea else null
	if sea:
		# Сначала горячее с камбуза, потом что есть в тюках.
		var g := Galley.of(sea)
		var hot := Galley.serve(g) if g else ""
		if hot != "":
			m.fed = G.sky.time
			_menu = hot
			return
		for id in Squad.EAT:
			if Hold.take(sea, id):
				m.fed = G.sky.time
				_menu = id
				return
	for id in Squad.EAT:
		if sea == null and s.count(id) > 0:
			s.store[id] = s.count(id) - 1
			m.fed = G.sky.time
			_rest = 11.0
			q.dine(11.0, id)
			return
	var bite := Stowage.grab(s, q.global_position, Squad.EAT)  # еда погружена, а шлюпка тут же
	if bite != "":
		m.fed = G.sky.time
		_rest = 11.0
		q.dine(11.0, bite)
		return
	if s.host:
		m.fed = G.sky.time  # поели из своего котла
		_rest = 11.0
		q.dine(11.0)
		return
	for id in Squad.EAT:
		if G.player.bag.count(id) > 0 and q.global_position.distance_to(G.player.global_position) < 20.0:
			ask_food()  # сперва подойдёт, а возьмёт из рук
			return
	if not s.sea and G.sky.time - float(m.fed) > Squad.MEAL * 4.0:
		G.say(Lang.t("%s уходит: в отряде нечего есть") % m.name, "bad")
		s.dismiss(q)
	elif G.rng.randf() < 0.1 and not Victual.is_cook(s, m):  # повар не просит, а добывает
		G.say(Lang.t("%s: я бы поел") % m.name)


## В шлюпке: ест сидя, из того, что в ней везут, а нет - из рюкзака игрока, он рядом. rows - на вёслах: жуёт на ходу.
func snack(q: Person, rows: bool, dt: float) -> void:
	if G.sky.time - float(m.fed) <= s.meal() or not _peckish(dt):
		return
	var id := Stowage.grab(s, q.global_position, Squad.EAT)
	if id == "" and q.global_position.distance_to(G.player.global_position) < 9.0:
		for e in Squad.EAT:
			if id == "" and G.player.bag.count(e) > 0:
				G.player.bag.take(e, 1)
				id = e
	if id == "":
		if G.rng.randf() < 0.05:
			G.say(Lang.t("%s: я бы поел") % m.name)
		return
	m.fed = G.sky.time
	if not rows:
		q.dine(11.0, id)


var _beg := 0.0  # с: идёт к игроку за едой


func ask_food() -> void:
	_beg = 25.0


## Подошёл вплотную - взял из рюкзака, сел в стороне и ест.
func _to_bag(q: Person, dt: float) -> Array:
	_beg -= dt
	var v := Brain.to(q, G.player.global_position)
	if v.length() > 1.9 or absf(v.y) > 2.0:
		if v.length() > 24.0:
			_beg = 0.0
		q.state = "walk"
		return [v.normalized(), 2.4]
	_beg = 0.0
	for id in Squad.EAT:
		if G.player.bag.count(id) > 0:
			G.player.bag.take(id, 1)
			m.fed = G.sky.time
			_rest = 11.0
			q.dine(11.0, id)
			G.snd.at("pick", q.global_position, -8.0)
			G.say(Lang.t("%s берёт из рюкзака: %s") % [m.name, Lang.low(Items.title(id))])
			break
	return [Vector3.ZERO, 0.0]


var board := {}  # место за общим столом, пока идёт к нему и ест, см. Feast
var board_t := 0.0
var _gut := 0.0


## Пора ли заглянуть в котёл и тюки: раз в секунду. Каждый кадр это дорого, а еда за кадр не появится.
func _peckish(dt: float) -> bool:
	_gut -= dt
	if _gut > 0.0:
		return false
	_gut = 1.0
	return true


var _toss := 0.0  # сколько уже ночью не может дойти до своего места, оно рядом
var _near_bed := INF  # ближе этого к кровати ещё не подходил
var _near_road := INF  # и сколько ещё оставалось идти вокруг дома до двери
var _nap := 0.0  # с: лежит не на своём месте
var _tries := 0


const BED := 21.4  # в этот час ложатся, даже если летом ещё светло


## Стемнело - дела кончены: посидят у огня и спать. Прежде работали до десяти, и зимой половина ночи уходила на беготню с досками.
static func late() -> bool:
	var h := G.sky.hour()
	return h < 5.4 or h > BED or h > 19.0 and G.sky.dark()


## Ночь: спят у костра рядом с игроком или у места работы. Место занято или загорожено - ложится, где пришлось, а не топчется до утра.
func _night(q: Person, dt: float) -> Array:
	s._free(q)
	var was := _toss
	_toss += dt if q.state == "walk" else 0.0
	if was < 45.0 and _toss >= 45.0 and G.game.auto:
		var bed := s.bed_of(m)
		print("    не дошёл до постели: %s, стоит %s, кровать %s, ближе всего был в %.1f м, дорога %s, упирался %d, рядом %s" % [q.pname, q.global_position.snappedf(0.1), bed.xf.origin.snappedf(0.1) if bed else Vector3.INF, _near_bed, Array(road).map(func(p: Vector3) -> Vector3: return p.snappedf(0.1)), q._path_v, G.folk.people.filter(func(o: Variant) -> bool: return is_instance_valid(o) and o != q and (o as Person).global_position.distance_to(q.global_position) < 2.0).map(func(o: Person) -> String: return "%s %s" % [o.pname, o.state])])
	if q.lodging == null and q.state == "sleep" and _toss >= 45.0 and _tries < 3:
		_nap += dt
		if _nap > 25.0:
			# Прилёг, где пришлось, а кровать в доме свободна: у дверей уже не тесно, пробует снова.
			_nap = 0.0
			_toss = 0.0
			_tries += 1
			_near_bed = INF
			_near_road = INF
			road.clear()
			q._get_up()
			q.state = "walk"
	var how := "sit" if G.sky.hour() < BED and G.sky.hour() > 12.0 else "sleep"
	var own := Lodger.drive(self, q, dt, how)
	if not own.is_empty():
		return own
	var me := G.player.global_position
	# Лагерь под боком - спутник ложится в шалаше, а не на землю у ног игрока.
	var home: bool = not s.camp.is_empty() and (m.job != "follow" or G.flat((s.camp.at as Vector3) - me).length() < 45.0)
	home = home or s.post.has(m)
	if home or s.cabins.lives():
		var b := s.bed_of(m) if home else s.cabins.bed_of(m)
		if b and (_toss < 45.0 or q.lodging != null):
			return _to_bed(q, b, how)
		var n: Variant = s.cabins.nook(m)
		if n != null and not b:
			return _to_floor(q, n, how)
	q.lodging = null
	var c: Vector3 = me if m.job == "follow" or s.depot == Vector3.INF else s.post.camp.at if s.post.has(m) else s.depot
	if m.job == "follow":
		# Игрок ночью ходит и строит рядом: ложатся один раз, а не перебегают за ним с места на место до утра.
		if s.den == Vector3.INF or G.flat(s.den - me).length() > 28.0:
			s.den = me
		c = s.den
	var f := G.fires.near_lit(c, 16.0)
	if f:
		c = f.global_position
	var a := float(s.mates.find(m)) * 1.05 + 0.6
	var bed := c + Vector3(cos(a), 0, sin(a)) * 2.4
	var v := Brain.to(q, bed)
	if m.job == "follow" and v.length() > 28.0 and q.state in ["sit", "sleep"]:
		q.state = "walk"  # игрок снялся с места среди ночи: спутник не досыпает, а догоняет
	var here := v.length() <= 1.0 or _toss > 60.0 and v.length() < 9.0
	if not here and q.state != "sleep":
		q.state = "walk"
		return [v.normalized(), 1.8 if v.length() < 12.0 else 4.0]
	if q.state != "sleep" and here:
		q.home = q.global_position
		q.state = how
	return [Vector3.ZERO, 0.0]


## Под крышу, а кровати не досталось: стелет на полу лежанку. Свёрнутую носит с собой, на первую уходит волокно из запаса.
func _to_floor(q: Person, x: Transform3D, how: String) -> Array:
	var at := x.origin
	var v := Brain.to(q, at)
	if v.length() > (1.2 if came.distance_to(at) < 0.1 else 0.5) or absf(q.global_position.y - at.y) > 1.5:
		q.state = "walk"
		_bed_at = at
		return [v.normalized(), 1.8]
	if how == "sleep" and q.state != "sleep":
		if not m.has("roll"):
			m.roll = 1
			s.add("fiber", -mini(s.count("fiber"), int(Furnish.COST.bedroll.fiber)))
			G.snd.at("place_wood2", at, -14.0)
		q.lodging = Transform3D(Basis(Vector3.UP, x.basis.get_euler().y), at)
		q.rolled = true
	q.home = q.global_position
	q.state = how
	return [Vector3.ZERO, 0.0]


func _to_bed(q: Person, b: Build.Piece, how: String) -> Array:
	var v := Brain.to(q, b.xf.origin)
	var far := q.global_position.distance_to(b.xf.origin)
	# Дверь бывает с другой стороны дома: вокруг него идут, а до кровати по прямой ближе не становится.
	var left := INF
	if not road.is_empty():
		left = G.flat(road[0] - q.global_position).length() + road[-1].distance_to(b.xf.origin)
		for i in road.size() - 1:
			left += G.flat(road[i + 1] - road[i]).length()
	if far < _near_bed - 0.5 or left < _near_road - 0.5:
		_near_bed = minf(_near_bed, far)
		_near_road = minf(_near_road, left)
		_toss = 0.0  # идёт, а не топчется: время считают только без толку
	# В шалаше садятся и ложатся на свою лежанку: кто сел в полутора шагах от неё, тот загородил вход остальным.
	# v бывает короткой и посреди дороги: за углом дома до двери ещё идти, а в эту сторону уже дошёл. Ложатся только у самой кровати.
	if far > 3.4 or v.length() > (2.6 if came.distance_to(b.xf.origin) < 0.1 else 0.5 if b.data.has("tent") and b.fix != "sling" and _toss < 30.0 else 1.55) or absf(q.global_position.y - b.xf.origin.y) > 1.6:
		q.state = "walk"
		_bed_at = b.xf.origin
		return [v.normalized(), 1.8]
	if how == "sleep":
		var top := Berth.lie(b).origin
		if b.fix != "sling" and top.y - q.global_position.y > 0.9 and q.state != "sleep":
			# Второй ярус нар: лезет по лесенке в ногах. Одним шагом туда не попасть, и он засыпал под нарами на полу.
			var foot := b.xf * Vector3(0, 0, -b.size.z * 0.5 - 0.42)
			foot.y = q.global_position.y
			if not Person.fits(foot + Vector3(0, 0.05, 0)):
				foot = q.global_position  # лесенка у самой стены: влезает сбоку
			trip = Trip.walk(PackedVector3Array([foot, Vector3(foot.x, top.y, foot.z), top]))
			return [Vector3.INF, 0.0]
		q.lodging = Berth.lie(b)
	q.home = q.global_position
	q.state = how
	return [Vector3.ZERO, 0.0]


## Стрелок: бьёт хищников и налётчиков, на своих не поднимает лук.
func _target(q: Person, far: float) -> Node3D:
	var best: Node3D = null
	var bd := far
	for c in G.fauna.list:
		if c.dead or c.tame or c.state != "hunt":
			continue
		var d := c.global_position.distance_to(q.global_position)
		if d < bd:
			bd = d
			best = c
	for o in G.folk.people:
		if not is_instance_valid(o):
			continue
		if o.brain is War.Warrior and (o.brain as War.Warrior).attack and not o.dead and not (o.brain as War.Warrior).retreat and not (o.brain as War.Warrior).down:
			var d := o.global_position.distance_to(q.global_position)
			if d < bd:
				bd = d
				best = o
	return best


func _shoot(q: Person, dt: float, far: float) -> bool:
	_shot -= dt
	var t := _target(q, far)
	if t == null:
		return false
	tool = "bow"
	task = "aim"
	var v := Brain.to(q, t.global_position)
	q._yaw = lerp_angle(q._yaw, atan2(-v.x, -v.z), 1.0 - exp(-dt * 8.0))
	if _shot < 0.0:
		_shot = 2.0
		var from := q.global_position + Vector3(0, 1.4, 0) + v.normalized() * 0.6
		var to := t.global_position + Vector3(0, 0.7, 0)
		var fly := from.distance_to(to) / 30.0
		Shot.fire(from, (to + Vector3(0, 4.9 * fly * fly, 0) - from).normalized() * 30.0, "arrow", 20.0, q)
		G.snd.at("bow", from)
	return true


func _guard(q: Person, dt: float) -> Array:
	if _shoot(q, dt, 26.0):
		return [Vector3.ZERO, 0.0]
	var p := G.vec(m.get("post", G.arr(q.global_position)))
	_think -= dt
	if _think < 0.0:
		_think = G.rng.randf_range(5.0, 11.0)
		var a := G.rng.randf() * TAU
		m.walk = G.arr(p + Vector3(cos(a), 0, sin(a)) * G.rng.randf_range(3.0, 8.0))
	var v := Brain.to(q, G.vec(m.get("walk", G.arr(p))))
	q.state = "walk" if v.length() > 1.0 else "idle"
	return [v.normalized(), 1.3 if v.length() > 1.0 else 0.0]


# --- на борту


func riding() -> bool:
	return m.role != "" and is_instance_valid(ship) and not post.is_empty()


## Ничем важным не занят: можно и в рядовые.
func loose() -> bool:
	return mourn == null and riding() and not _served and duty.is_empty() and chore.is_empty() and visit.is_empty() and down <= 0.0 and haul == null and stow == null and not shore and not is_same(s.setup.get("who"), m)


## То же на суше: ни дела, ни ноши, ни дороги.
func free_ashore() -> bool:
	return mourn == null and not riding() and haul == null and trip == null and high.is_empty() and duty.is_empty() and chore.is_empty() and visit.is_empty() and not shore and not is_instance_valid(ferry)


## Сошёл с судна на берег и свободен: не в шлюпке и не у неё.
func on_sand() -> bool:
	return shore and s.ashore and mourn == null and not riding() and haul == null and trip == null and duty.is_empty() and chore.is_empty() and gang.is_empty() and not is_instance_valid(ferry) and not s.boats.any(func(l: Lighter) -> bool: return m in l.men and l._step != "land")


## Сбило с ног: полежит и встанет. false - уже лежит, второй раз не бьёт.
func floored(q: Person, secs: float, dmg: float) -> bool:
	if down > 0.0:
		return false
	down = secs
	if not duty.is_empty():
		s.stock.drop(duty)
		duty = {}
	q._carry("")
	q.hp = maxf(5.0, q.hp - dmg)
	G.snd.say(q, "hurt", 1.0)
	return true


var afoot := false  # стоит на земле или на чужой палубе: на своё судно ещё надо попасть
var _trek := 0.0  # сколько секунд идёт к судну вне взгляда
var _miles := 0.0  # и сколько метров до него было, когда пошёл


## Идёт ли ещё на судно ногами. Вне взгляда тоже идёт: отвернулся игрок на миг - человек не оказывается на палубе за сто метров.
## Но если дороги нет, а смотреть некому, через время, за которое точно дошёл бы, он на месте.
func _trudges(q: Person, dt: float) -> bool:
	if not afoot:
		return false
	if not Boarding.hidden(q.global_position):
		_trek = 0.0
		return true
	var far := G.flat(q.global_position - ship.global_position).length()
	if _trek <= 0.0:
		_miles = far
	_trek += dt
	return far < 300.0 and _trek < _miles / 0.8 + 40.0  # вплавь - меньше метра в секунду
var _ways := {}  # сходни, по которым можно подняться
var _ways_t := -10000


func _over_deck(a: Vector3) -> bool:
	return absf(a.x) < ship._wide * 0.5 + 0.4 and absf(a.z) < ship._len * 0.5 + 0.6 and a.y > -0.6


## Назначен на судно, а сам на берегу: идёт к сходням и по ним на палубу. Сходней нет - вброд или вплавь к борту и по борту наверх.
func _embark(q: Person, a: Vector3) -> Array:
	q.collision_layer = G.LAYER_BODY
	if not q._steps.is_empty():
		s._free(q)
	q._get_up()
	var now := Time.get_ticks_msec()
	if now - _ways_t > 3000:
		_ways_t = now
		_ways = Boarding.gate(G.folk.at(ship.global_position, 160.0), ship)
	if not _ways.is_empty():
		gang = {"ship": ship, "on": true, "p": _ways.foot}
		return [Vector3.ZERO, 0.0]
	var e := 1.0 if a.x >= 0.0 else -1.0
	var z := clampf(a.z, -ship._len * 0.3, ship._len * 0.3)
	var d := Brain.to(q, ship.global_transform * Vector3(e * (ship._wide * 0.5 + 0.6), 0, z))
	if d.length() < 1.6:
		Boarding.send(q, ship.global_transform * Mate.on_deck(ship, Vector3(e * ship._wide * 0.25, 0, z)), ship, ship)
		return [Vector3.ZERO, 0.0]
	q.state = "walk"
	return [d.normalized(), 2.2]


func _aboard(q: Person, dt: float) -> Array:
	if s.plunder.prize.hand(self, q, dt):
		return [Vector3.ZERO, 0.0]
	if post.is_empty():
		var walks := _trudges(q, dt)
		var a := ship.global_transform.affine_inverse() * q.global_position
		if walks and not _over_deck(a):
			return _embark(q, a)
		afoot = false
		_trek = 0.0
		if not walks and _over_deck(a) and not q.newborn() and not Rim.blind(q.global_position):
			# Стоит на палубе на виду: место ему дали новое, и он до него идёт, а не оказывается там через всё судно.
			var on := Mate.on_deck(ship, a)
			if absf(on.y - a.y) < 1.2:
				a = on
				walks = true
		post = _station()
		_goal = {}
		_post = {}
		if walks:
			# Уже на палубе, но не на своём месте: дойдёт до него.
			post = {"at": a, "yaw": angle_difference(ship.global_rotation.y, q._yaw)}
			_served = true
		q.reset_physics_interpolation()
	q.ride(ship)
	q.global_position = ship.global_transform * (post.at as Vector3)
	q._yaw = ship.global_rotation.y + float(post.yaw)
	q.velocity = Vector3.ZERO
	if down > 0.0:
		down -= dt
		q.state = "sleep"
		return [Vector3.ZERO, 0.0]
	if Raid.defend(self, q, dt):
		return [Vector3.ZERO, 0.0]
	if mourn:
		if not is_instance_valid(mourn.rite) or mourn.rite.is_queued_for_deletion() or mourn.rite.stage == "lie" or not mourn.rite is Burial.Deck:
			mourn = null
			q.poles = 0
		else:
			(mourn.rite as Burial.Deck).serve(self, q, mourn, dt)
			return [Vector3.ZERO, 0.0]
	if s.breaker.hand(self, q, dt):
		return [Vector3.ZERO, 0.0]
	if s.court.aboard(self, q, dt):
		return [Vector3.ZERO, 0.0]
	if ship.side_ladder and ship.side_ladder.mate(self, q, dt) or Falls.mate(self, q, dt) or Weigh.mate(self, q, dt) or DeckLine.mate(self, q, dt):
		return [Vector3.ZERO, 0.0]
	if duty.is_empty() and _tote(q, dt):
		return [Vector3.ZERO, 0.0]
	if duty.is_empty() and _canvas_due():
		_sailor(q, dt)
		return [Vector3.ZERO, 0.0]
	if G.folk.report.hand(self, q, dt):
		return [Vector3.ZERO, 0.0]
	if duty.is_empty() and s.mend.hand(self, q, dt):
		return [Vector3.ZERO, 0.0]
	if duty.is_empty() and s.recoat.hand(self, q, dt):
		return [Vector3.ZERO, 0.0]
	if s.stock.hand(self, q, dt):
		return [Vector3.ZERO, 0.0]
	if s.strip.hand(self, q, dt):
		return [Vector3.ZERO, 0.0]
	if _row(q, dt) or _serve(q, dt) or not keep.is_empty() and Deckhands.hold(self, q, dt) or _home_life(q, dt):
		return [Vector3.ZERO, 0.0]
	if m.get("watch", false) and s.ashore:
		# Караул: обходит палубу, отбивается и откачивает воду.
		_watch(q, dt)
		return [Vector3.ZERO, 0.0]
	if m.get("out", false):
		q.state = "sit"  # выгнанный не работает, но живёт и ест со всеми
		return [Vector3.ZERO, 0.0]
	var role := str(m.role)
	if s.alert != "" and role != "helm":
		role = "sail" if s.alert == "all" else "gun"
	match role:
		"helm":
			_steer(q, dt)
		"sail":
			_sailor(q, dt)
		"cook":
			_cook(q, dt)
		"carp":
			_carpenter(q, dt)
		"look":
			_lookout(q, dt)
		"guard":
			if not _shoot(q, dt, 34.0):
				q.state = "idle"
		"gun":
			_gunner(q, dt)
	return [Vector3.ZERO, 0.0]


## Велено идти, а паруса ещё не стоят: матрос сперва ставит их, гамаки, доклады и обед подождут.
func _canvas_due() -> bool:
	if m.role != "sail" or not s.go or s.alert != "" or s.canvas < 0.05 or m.get("out", false) or m.has("held") or ship.water > 0.12:
		return false
	for p: Build.Piece in ship.rig.trim()[1]:
		if p.data.has("sail") and float(p.data.get("up", 0.0)) < _cloth(p) - 0.05:
			return true
	return false


## Сколько этого паруса нужно сейчас. Круто к ветру прямые паруса только толкают назад: их убирают и идут под косыми.
func _cloth(p: Build.Piece) -> float:
	if not s.go or s.lee or G.folk.elder.voyage.holds(s) or ship.pilot and ship.pilot.held() or ship.oars_till > Time.get_ticks_msec():
		return 0.0
	var want := s.canvas if G.sky.wind < 0.85 else minf(s.canvas, 0.35)
	if p.fix == "yard":
		var w: Vector3 = ship.rig.trim()[0]
		var ahead := -w.normalized().dot(Vector3(0, 0, -1))
		if ahead > (0.42 if float(p.data.get("up", 0.0)) > 0.5 else 0.30) and ship.rig.trim()[1].any(func(o: Build.Piece) -> bool: return o.fix != "yard" and o.data.has("sail")):
			return 0.0
	return want


## На вёслах: своего весла не нужно, их хватает у судна. Садятся по двое на банку, спиной к носу. true - занят этим.
func _row(q: Person, dt: float) -> bool:
	if m.role == "helm" and not s.go and ship.driven and not _relieved():
		ship.driven = false  # велено стоять: рулевой мог уйти обедать, а гребли бы дальше
	if ship.rows.is_empty() or m.role == "helm" and not _relieved() or s.alert != "" or m.get("out", false) or m.has("held") or ship.water > 0.12:
		return false
	var free := ship.oar_call()
	if free.is_empty():
		return false
	var men := s.mates.filter(func(o: Dictionary) -> bool: return not (o.role == "helm" and not _relieved()) and not o.get("out", false) and not o.has("held"))
	var i := -1
	for k in men.size():
		if is_same(men[k], m):
			i = k
	if i < 0 or i >= free.size() * 2:
		return false
	# Сперва по одному на каждую пару, потом вторым номером.
	var pair: int = free[i % free.size()]
	var seat := Rowing.seat_at(ship.parts, ship.rows[pair], 1.0 if i < free.size() else -1.0)
	if seat == Vector3.INF:
		return false
	if _walk(q, {"at": seat, "yaw": PI}, dt):
		q.state = "sit"
		task = "row"
		ship.man(pair)
	return true


var lined := false  # у каната или с шестом
var weighing := false  # у якорного каната
var _served := false  # был у пушек, надо вернуться на пост


## Люки и пушки: по приказу поднимают крышки, накатывают и откатывают. Рулевой на ходу и капитан не отвлекаются. true - занят этим.
func _serve(q: Person, dt: float) -> bool:
	var B := ship.battery
	if m.role == "helm" and s.go or m.get("out", false) or _captain(m) and s.mates.size() > 1:
		return false
	var j := B.take(m, post.at) if B.busy_now() else {}
	if j.is_empty():
		if _served:
			_served = not _walk(q, _station_now(), dt)
			if not _served:
				_goal = {}
				_post = {}
		return _served
	_served = true
	_meal = 0.0
	_clear_dish()
	if is_same(s.setup.get("who"), m):
		s.setup = {}
	stride = 0.0
	var to := B.stand(j, m)
	if j.gun != null and B.moving(j.gun) and (post.at as Vector3).distance_to(to.at) < 0.5:
		post.at = to.at  # идёт вместе с пушкой
		post.yaw = lerp_angle(float(post.yaw), float(to.yaw), 1.0 - exp(-dt * 9.0))
	elif not _walk(q, to, dt):
		return true
	q.state = "work"
	task = "haul"
	B.work(j)
	return true


var _rig_at: Dictionary = {}  # где стоит, пока вяжет ванты


## Место у мачты, которой ещё не хватает снастей: у борта, где крепятся ванты.
func _rig_place() -> Dictionary:
	for p: Build.Piece in ship.parts:
		if p.item != "mast" or p.owner_id < 0 or p.data.get("step", "") == "bow":
			continue
		if Rigging.all(ship.piece_at(ship.shape_owner_get_shape_index(p.owner_id, 0))).any(func(e: Dictionary) -> bool: return not e.done and str(e.get("no", "")) == ""):
			var e := 1.0 if G.rng.randf() < 0.5 else -1.0
			return {"at": Mate.on_deck(ship, Vector3(e * ship._wide * 0.32, 0, p.xf.origin.z + 0.6)), "yaw": -e * PI * 0.5}
	return {}


## Привезённое шлюпкой несёт с палубы в трюм сам. true - занят этим. Ноша записана за ним: уйдёт из виду - не пропадёт.
func _tote(q: Person, dt: float) -> bool:
	if not m.has("tote"):
		return false
	var a: Array = m.tote
	q._carry(str(a[0]))
	var h := Freight.hatch_of(ship)
	if not _walk(q, {"at": h.deck if h.flat else h.hold, "yaw": float(post.yaw)}, dt):
		return true
	q._carry("")
	m.erase("tote")
	var left := Hold.stow(ship, a[0], int(a[1]))
	G.snd.at("place_wood2", q.global_position, -6.0)
	if left > 0:
		s.add(a[0], left)
		s.hold_full = true
		if Time.get_ticks_msec() > s._full:
			s._full = Time.get_ticks_msec() + 30000
			G.say(Lang.t("Трюм полон, остальное осталось в лагере"), "bad")
	return true


## Общее дело команды: матросы оснащают мачты, плотники шьют корпус, на берегу все скребут днище.
func _common(q: Person, dt: float, can: Array) -> bool:
	if not s.task in can:
		return false
	if s.task == "rig":
		# Такелажат у самой мачты, а не с поста.
		if _rig_at.is_empty():
			_rig_at = _rig_place()
		if not _rig_at.is_empty() and not _walk(q, _rig_at, dt):
			return true
	q.state = "work"
	task = "tie" if s.task == "rig" else "bail"
	_job -= dt * s.pace(ship)
	if _job > 0.0:
		return true
	_job = 7.0
	_rig_at = {}
	var b := G.player.bag
	var near := G.player.deck == ship or G.player.vehicle == ship
	var camp := s.depot != Vector3.INF and s.depot.distance_to(ship.global_position) < 40.0
	var have := func(id: String) -> int: return Hold.count(ship, id) + (s.count(id) if camp else 0) + (b.have(id, false) if near else 0)
	var spend := func(id: String, n: int) -> void:
		var k := mini(n, Hold.count(ship, id))
		if k > 0:
			Hold.take(ship, id, k)
		var j := mini(n - k, s.count(id)) if camp else 0
		s.store[id] = s.count(id) - j
		if n - k - j > 0:
			b.spend(id, n - k - j, false)
	match s.task:
		"rig":
			var miss := ""
			for p: Build.Piece in ship.parts.duplicate():
				if p.item != "mast" or p.owner_id < 0 or p.data.get("step", "") == "bow":
					continue
				for e: Dictionary in Rigging.all(ship.piece_at(ship.shape_owner_get_shape_index(p.owner_id, 0))):
					if e.done or str(e.get("no", "")) != "":
						continue
					var bad := Rigging.make(e, have, spend)
					if bad == "":
						ship.rig.refresh()
						G.snd.any("creak", 3, ship.global_position, -6.0)
						G.say(Lang.t("%s: %s - готово") % [m.name, Lang.low(e.name)])
						return true
					miss = bad if miss == "" else miss
			s.task = ""
			G.say(Lang.t("Оснастка закончена") if miss == "" else Lang.t("Оснастку не закончить, %s") % miss, "ok" if miss == "" else "bad")
	return true


## Плотник: ведёт достройку. Течь и воду берут на себя все, кого позовёт Repair.
func _carpenter(q: Person, dt: float) -> void:
	q.state = "idle"
	_common(q, dt, ["rig"])  # течь и воду берёт на себя Repair


func _watch(q: Person, dt: float) -> void:
	if _shoot(q, dt, 40.0):
		return
	q.state = "idle"
	_think -= dt
	if _think < 0.0:
		_think = G.rng.randf_range(9.0, 18.0)
		post = {"at": on_deck(ship, Vector3(G.rng.randf_range(-0.25, 0.25) * ship._wide, 0, G.rng.randf_range(-0.34, 0.34) * ship._len)), "yaw": G.rng.randf() * TAU}


## Вперёдсмотрящий: землю, мель и чужое судно видит раньше всех.
func _lookout(q: Person, dt: float) -> void:
	q.state = "idle"
	_job -= dt
	if _job > 0.0:
		return
	_job = 6.0
	var fw := -ship.global_basis.z
	for i in 9:
		var d := fw.rotated(Vector3.UP, (i - 4) * 0.28)
		for r: float in [120.0, 220.0, 340.0]:
			var p := ship.global_position + d * r
			if G.world.water_level(p.x, p.z) < -900.0:
				return  # о земле кричат и бегут к капитану: см. Report


## Пост на судне: у штурвала, у мачты, у пушки, на носу. Выбираем палубу под открытым небом.
## Быт на судне: ночью спят в гамаках, капитан в каюте, едят за столом из мисок, обживают палубу. true - занят этим.
func _home_life(q: Person, dt: float) -> bool:
	stride = 0.0
	# Который он по счёту в команде без капитана и сколько их всего.
	_roll_t -= 1
	if _roll_t <= 0 or _roll_of != s.mates.size():
		_roll_t = 30
		_roll_of = s.mates.size()
		_roll_i = 0
		_roll_n = 0
		for o in s.mates:
			if o.get("cap", false):
				continue
			if is_same(o, m):
				_roll_i = _roll_n
			_roll_n += 1
	var i := _roll_i
	var n := _roll_n
	var h := G.sky.hour()
	var night := h > 22.0 or h < 5.4
	var held: bool = s.alert != "" or m.get("watch", false) and s.ashore or m.role == "helm" and s.go or ship.water > 0.12
	# Ночью четверть команды на вахте, смены чередуются.
	var duty := (i + int(G.sky.time)) % 4 == 0
	if night and not held and not duty:
		var b := Berth.bunk(ship, i, n, _captain(m))
		if not b.is_empty():
			_clear_dish()
			if _walk(q, b, dt):
				q.state = "sleep"
			return true
	if q.state == "sleep":
		q.state = "idle"
	if _meal > 0.0:
		var c := Berth.seat(ship, i, n)
		if c.is_empty() or held:
			_meal = 0.0
			_clear_dish()
		elif _walk(q, c, dt):
			q.state = "sit"
			_meal -= dt
			q.dine(maxf(_meal, 0.1), _menu)
			if _dish == null and Items.get_def(_menu).get("back", "") != "bowl":
				_dish = Node3D.new()  # миску держит в руке, а к хлебу и мясу на столе стоит кружка
				ship.add_child(_dish)
				_dish.position = c.bowl
				G.item_model({"id": "tea_cup", "n": 1}, _dish)
			if _meal <= 0.0:
				_clear_dish()
		if _meal > 0.0:
			return true
	elif G.sky.time - float(m.fed) > s.meal() and _peckish(dt):
		var was := float(m.fed)
		_eat(q)
		if float(m.fed) != was and not held and not Berth.seat(ship, i, n).is_empty():
			_meal = Berth.DAY_MEAL
			return true
	# Заказ на перевозку: опускают купленное в трюм, поднимают проданное.
	if not held and not night and m.role != "helm" and not m.get("out", false) and G.folk.freight.on_deck(self, q, dt):
		return true
	# Обживают палубу: гамак, лежанка, стол с лавками. Своё у каждого с собой, на стол нужны доски.
	if s.setup.has("on") and s.setup.on != ship.get_instance_id():
		s.setup = {}  # перешли на другое судно
	if s.setup.is_empty() and not held and not night and m.role != "helm" and not _captain(m) and not G.folk.refit.bare(ship):
		_setup -= dt
		if _setup <= 0.0:
			_setup = 6.0 + randf() * 5.0
			_next_berth(n)
	if not s.setup.is_empty() and is_same(s.setup.get("who"), m):
		var w := s.setup
		if held or night:
			s.setup = {}
			return false
		var at: Vector3 = w.at
		var l := Berth.level_at(ship, at.y - 0.3)
		at.y = float(l.y)
		at.x -= signf(at.x) * 0.75
		if _walk(q, {"at": at, "yaw": -PI * 0.5 * signf(at.x)}, dt):
			q.state = "work"
			task = "build"
			tool = "hammer"
			w.t = float(w.t) - dt
			if float(w.t) <= 0.0:
				for id: String in w.need:
					var k := mini(int(w.need[id]), Hold.count(ship, id))
					Hold.take(ship, id, k)
					if k < int(w.need[id]):
						s.store[id] = s.count(id) - (int(w.need[id]) - k)
				(w.put as Callable).call()
				G.snd.at("place_wood2", q.global_position, -4.0)
				s.setup = {}
				_next_berth(n)  # раз спустился с инструментом, берётся и за следующее, а не ходят за каждым гамаком по очереди
		return true
	# Вернуться на свой пост.
	if _goal.is_empty():
		return false
	if _walk(q, _station_now(), dt):
		_goal = {}
		_post = {}
		return false
	return true


## Взяться за то, чего ещё не хватает для житья: гамак, лежанку, стол. Досок нет - оставляет до поры.
func _next_berth(n: int) -> void:
	var w := Berth.missing(ship, n)
	for id: String in w.get("need", {}):
		if Hold.count(ship, id) + (s.count(id) if s.depot != Vector3.INF and s.depot.distance_to(ship.global_position) < 40.0 else 0) < int(w.need[id]):
			return
	if w.is_empty():
		return
	w.who = m
	w.on = ship.get_instance_id()
	w.t = 5.0
	s.setup = w


var _post: Dictionary = {}
var _roll_t := 0
var _roll_of := -1
var _roll_i := 0  # который он в команде без капитана
var _roll_n := 0


## Пост считают один раз: луч по палубе дорог.
func _station_now() -> Dictionary:
	if _post.is_empty():
		_post = _station()
	return _post


static func _captain(o: Dictionary) -> bool:
	return o.get("cap", false)


func _clear_dish() -> void:
	if is_instance_valid(_dish):
		_dish.queue_free()
	_dish = null


## Дойти по судну до места. true - уже там.
func _walk(q: Person, to: Dictionary, dt: float, sp := 1.7) -> bool:
	if _goal.is_empty() or (_goal.at as Vector3).distance_to(to.at) > 0.05:
		_goal = {"at": to.at, "yaw": to.yaw}
		_path = Berth.way(ship, post.at, to.at)
	if _path.is_empty():
		post.yaw = lerp_angle(float(post.yaw), float(to.yaw), 1.0 - exp(-dt * 9.0))
		q.step_down(dt)
		return true
	var v: Vector3 = (_path[0] as Vector3) - (post.at as Vector3)
	stride = sp
	var step := stride * dt
	# За один раз - сколько положено по времени, хоть и через несколько углов: кого не видно, думает реже, но ходит так же быстро.
	while v.length() <= step:
		step -= v.length()
		post.at = _path[0]
		_path.pop_front()
		if _path.is_empty():
			break
		v = (_path[0] as Vector3) - (post.at as Vector3)
	if not _path.is_empty():
		post.at = (post.at as Vector3) + v.normalized() * step
	if G.flat(v).length() > 0.05:
		post.yaw = lerp_angle(float(post.yaw), atan2(-v.x, -v.z), 1.0 - exp(-dt * 9.0))
	q.state = "walk"
	if absf(v.y) > 0.3 and absf(v.y) > G.flat(v).length() * 0.6:
		q.state = "work"  # по трапу лезет, а не шагает в воздухе
		task = "climb"
		tool = ""
		stride = 0.0
	else:
		q.step_over(dt, ship)
	return false


func _station() -> Dictionary:
	var at := Vector3.ZERO
	var yaw := 0.0
	var want := Vector3(0, 0, 0)
	var role := str(m.role)
	var same := s.mates.filter(func(o: Dictionary) -> bool: return o.role == m.role)
	if s.alert != "" and role != "helm":
		# Аврал: все у мачт или у пушек.
		role = "sail" if s.alert == "all" else "gun"
		same = s.mates.filter(func(o: Dictionary) -> bool: return o.role != "helm")
	var n := maxi(0, same.find(m))
	match role:
		"helm":
			for p in ship.parts:
				if p.item == "helm":
					want = p.xf.origin + Vector3(0, 0, 0.75)
				elif p.data.get("form", "") == "rudder" and p.data.get("tiller", false):
					# У румпеля: сидя на кормовой банке, а нет её - стоя сбоку.
					var tip := p.xf.origin.z - float(p.data.get("arm", 0.95))
					for o in ship.parts:
						if o.data.get("form", "") == "thwart" and absf(o.xf.origin.z - tip) < 0.75:
							return {"at": o.xf * Vector3(0, 0, float(o.data.half) * 0.62) - Vector3(0, 0.10, 0), "yaw": 0.0, "sit": true}
					want = Vector3(0.45, 0, tip + 0.1)
		"sail":
			var masts := ship.parts.filter(func(p: Build.Piece) -> bool: return p.item == "mast" and p.data.get("step", "") != "bow")
			if not masts.is_empty():
				var p: Build.Piece = masts[n % masts.size()]
				var k := n / masts.size()
				want = p.xf.origin + Vector3((0.7 + 0.5 * (k / 2)) * (1.0 if k % 2 else -1.0), 0, 0.6 + 0.4 * (k / 2))
		"gun":
			var guns := ship.battery.ranked()
			if not guns.is_empty():
				var p: Build.Piece = guns[n % guns.size()]
				yaw = p.xf.basis.get_euler().y
				if not ship.battery.slot_of(p).is_empty():
					# Сбоку от лафета: назад пушка катится при отдаче и когда её закатывают.
					var o := Battery.flat(p)
					var by := o * Vector3(0.74, -p.size.y * 0.5 + 0.02, 0.45)
					for l: Dictionary in Berth.levels(ship):
						if absf(float(l.y) - by.y) < 0.4 and Battery.walled(l, o.origin.z, by.z):
							by = o * Vector3(-0.74, -p.size.y * 0.5 + 0.02, 0.45)
							break
					return {"at": by, "yaw": yaw}
				want = p.xf.origin + p.xf.basis.z * 1.1
				return {"at": want - Vector3(0, p.size.y * 0.5 - 0.02, 0), "yaw": yaw}
		"guard":
			want = Vector3(0.7 if n % 2 else -0.7, 0, -ship._len * (0.28 - 0.12 * (n / 2)))
		"carp":
			want = Vector3(0.5 if n % 2 else -0.5, 0, ship._len * (0.04 + 0.08 * (n / 2)))
		"look":
			for p in ship.parts:
				if p.data.get("form", "") == "nest":
					return {"at": p.xf.origin + Vector3(0.55, -0.42, 0.3), "yaw": 0.0}
			want = Vector3(0, 0, -ship._len * 0.36)
		"cook":
			var g := Galley.of(ship)
			if g:
				var f := g.xf.basis.z
				return {"at": g.xf.origin + f * 0.72 - Vector3(0, Galley.SIZE.y * 0.5 - 0.02, 0), "yaw": g.xf.basis.get_euler().y}
			want = Vector3(-0.5, 0, ship._len * 0.16)
	var at_ := on_deck(ship, want)
	# В чужую каюту матрос не встаёт: ближайшее место снаружи.
	for i in 16:
		if not Berth.private(ship, at_):
			break
		at_ = on_deck(ship, want + Vector3(0, 0, (i / 2 + 1) * (0.7 if i % 2 else -0.7)))
	return {"at": at_ if role == "helm" else beside(ship, at_), "yaw": yaw}


## Это место на палубе или, если его заняли мачта, планка, бочка с водой, свободное в шаге от него: внутри них не стоят. И не там,
## куда закатывают пушку.
static func beside(ship: Vehicle, at: Vector3) -> Vector3:
	if ship.is_inside_tree() and (Berth._shut(ship, at) or Battery.runs_over(ship, at)):
		for r: float in [1.0, 2.0, 3.0]:
			for o: Vector3 in [Vector3(0, 0, 0.5), Vector3(0, 0, -0.5), Vector3(0.5, 0, 0), Vector3(-0.5, 0, 0), Vector3(0.6, 0, 0.8), Vector3(-0.6, 0, 0.8), Vector3(0.6, 0, -0.8), Vector3(-0.6, 0, -0.8)]:
				if Berth._free(ship, at + o * r, at + o * r) and not Battery.runs_over(ship, at + o * r):
					return at + o * r
	return at


## Место на палубе под открытым небом рядом с этим: луч сверху вниз сквозь пустоту до первой доски.
static func on_deck(ship: Vehicle, want: Vector3) -> Vector3:
	var at := Vector3.ZERO
	want.z = clampf(want.z, -ship._len * 0.42, ship._len * 0.42)
	var floors := Berth.levels(ship)
	var high := maxf(9.0, float(floors[-1].y) + 2.3) if not floors.is_empty() else 9.0  # у галеона ют выше девяти метров
	var top := ship.global_transform * Vector3(want.x, high, want.z)
	var best := -INF
	for i in 4:
		var o := top + ship.global_basis * Vector3((i % 2) * 0.4 - 0.2, 0, (i / 2) * 0.4 - 0.2)
		var from := o
		for k in 5:
			var h := G.ray(from, o - Vector3(0, 14, 0), G.LAYER_VEHICLE)
			if h.is_empty():
				break
			var p := ship.piece_at(h.shape) if h.collider == ship else null
			if p and (p.data.get("form", "") == "deck" or p.item in ["plank", "plank_dark"] and p.data.get("form", "") == ""):
				var l := ship.global_transform.affine_inverse() * (h.position as Vector3)
				if l.y > best:
					best = l.y
					at = l
				break
			from = (h.position as Vector3) - Vector3(0, 0.06, 0)
	if best == -INF:
		# Луч мог не достать: берём ближайшую доску палубы по списку деталей.
		var bd := 1e9
		for p in ship.parts:
			if p.data.get("form", "") == "deck":
				var d := Vector2(p.xf.origin.x - want.x, p.xf.origin.z - want.z).length() - p.xf.origin.y * 0.5
				if d < bd:
					bd = d
					at = p.xf.origin + Vector3(0, 0.05, 0)
		if bd > 1e8:
			at = Vector3(want.x, 0.4, want.z)
	return at + Vector3(0, 0.02, 0)


var _board := 1.0
var _board_t := -1.0


## Прямо против ветра под парусами не пройти: рулевой идёт галсами, то одним бортом к ветру, то другим. Косые паруса тянут под 64° к
## ветру, а прямые так круто не стоят: с реями ложатся шире, иначе матросы их уберут и судно встанет.
func _tack(dt: float) -> float:
	var w := Vehicle.wind_dir()
	var up := atan2(w.x, w.z)  # куда смотреть, чтобы идти ровно на ветер
	var d := angle_difference(up, s.course)
	var wide := _wide()
	var square := wide > 1.2
	if absf(d) > wide - 0.07:
		_board_t = -1.0
		return s.course
	if _by_oars(dt):
		return s.course
	var leg := 38.0 + (ship._len * 1.5 if square else 0.0)
	if _board_t < 0.0:
		# Курс почти точно на ветер: ложатся на тот борт, куда нос уже смотрит.
		_board = signf((d if absf(d) > 0.3 else angle_difference(up, ship.global_rotation.y)) + 0.01)
		_board_t = leg
		G.say(Lang.t("%s: ветер в лоб, идём галсами") % m.name)
	# Тяжёлое судно уваливает долго: время галса идёт, когда оно уже легло на него. Иначе рулевой крутит носом у ветра и стоит.
	_board_t -= dt * (1.0 if absf(angle_difference(ship.global_rotation.y, up + wide * _board)) < 0.5 else 0.12)
	if _board_t <= 0.0:
		_board = -_board
		_board_t = leg
	return up + wide * _board


var _oars := false
var _oars_t := 0.0


## Ветер в лоб, а на судне есть вёсла и кому грести: паруса убирают и идут прямо, а не лавируют у берега от мели к мели.
func _by_oars(dt: float) -> bool:
	_oars_t -= dt
	if _oars_t <= 0.0:
		_oars_t = 1.0
		var was := _oars
		_oars = _can_row()
		if _oars and not was:
			G.say(Lang.t("%s: ветер в лоб, убираем паруса и идём на вёслах") % m.name)
	if _oars:
		ship.oars_till = Time.get_ticks_msec() + 1500
	return _oars


func _can_row() -> bool:
	return not ship.rows.is_empty() and s.alert == "" and ship.water <= 0.12 and DeckLine.able(ship) > 0


## Круче этого к ветру судно не идёт.
func _wide() -> float:
	return 1.34 if ship.rig.trim()[1].any(func(o: Build.Piece) -> bool: return o.fix == "yard" and o.data.has("sail")) else 1.12


## Правит ли сейчас сам игрок. Велел команде идти самой - сидит у штурвала, а ведёт её рулевой.
func _relieved() -> bool:
	return G.player.vehicle == ship and not s.cruise.on()


## Рулевой держит курс. Идти или стоять, решает игрок.
func _steer(q: Person, dt: float) -> void:
	var low: bool = _station_now().get("sit", false)
	q.state = "sit" if low else "work"
	task = "" if low else "helm"
	if _relieved():
		return
	ship.driven = s.go
	if not s.go:
		ship.throttle = move_toward(ship.throttle, 0.0, dt)
		return
	if G.folk.elder.voyage.holds(s):
		ship.moored = true
		ship.throttle = move_toward(ship.throttle, 0.0, dt)
		return
	ship.moored = false
	if not ship.led and (ship._afloat or ship.beached()):
		if ship.pilot == null:
			ship.pilot = Pilot.new(ship)
		if ship.pilot.steer(self, dt):
			ship._steer = move_toward(ship._steer, 0.0, dt)
			ship.throttle = move_toward(ship.throttle, 0.0, dt)
			return
	var fw := -ship.global_basis.z
	var yaw := _shoal(_tack(dt), fw, dt)
	if _alt != INF and not _sails_to(yaw, false):
		_by_oars(dt)  # в обход мели осталось только против ветра: паруса долой, и об этом говорят
	if ship.pilot:
		yaw = ship.pilot.clear_of(yaw)
	var off := angle_difference(ship.global_rotation.y, yaw)
	if ship.led:
		return
	# Судно впереди: берёт в обход.
	var free := Flotilla.clear(ship, ship.linear_velocity * Vector3(1, 0, 1), dt)
	var aside := (free[0] as Vector3) + (free[1] as Vector3) * 2.0
	if aside.distance_to(ship.linear_velocity * Vector3(1, 0, 1)) > 0.4 and aside.length() > 0.3:
		off += clampf((fw * Vector3(1, 0, 1)).signed_angle_to(aside, Vector3.UP), -1.2, 1.2)
		ship.apply_central_force((free[1] as Vector3) * ship.mass * 0.3)
	if s.lee and ship.linear_velocity.dot(fw) > 0.15:
		ship.apply_central_force(-fw * ship.mass * 0.12)  # паруса обстенили: ход гасят, пока нос не отвернёт
	_pay_off(off, dt)
	if ship.linear_velocity.dot(fw) < -0.3:
		off = -off  # судно пятится под обстененными парусами: руль работает наоборот
	else:
		off -= ship.angular_velocity.y * 1.2  # одерживает поворот заранее, чтобы нос не укатился за курс
	ship._steer = move_toward(ship._steer, clampf(-off * 1.6, -1.0, 1.0), dt * 2.0 * s.pace(ship))
	ship.throttle = move_toward(ship.throttle, 0.8, dt * 0.5)


var _shoal_t := 0.0
var _alt := INF  # курс в обход мели, пока на нужном мелко
var _cried := 0.0  # когда последний раз кричали о мели


## Мель на пути: рулевой смотрит дальше, чем судно пройдёт, пока слушается руля, и глубину меряет по своей осадке. На нужном курсе
## мелко - берёт ближайший к нему, где глубоко и куда пускает ветер; негде - паруса убирают и ложатся в дрейф. want - курс, к
## которому поворачивают; отдаёт его или обходной.
func _shoal(want: float, fw: Vector3, dt: float) -> float:
	_shoal_t -= dt
	if _shoal_t > 0.0:
		return want if _alt == INF else _alt
	_shoal_t = 0.5
	# Шлюпке с осадкой по колено метр под килем ни к чему: иначе она к берегу не подойдёт вовсе. По дороге, что капитан промерил, - тоже.
	var need := ship.draft() + (0.35 if not Pilot._way_of(self).is_empty() else clampf(0.35 + (ship._len - 7.0) * 0.05, 0.35, 0.6))
	var way := maxf(0.0, ship.linear_velocity.dot(fw))
	var far := ship._len * 0.5 + 12.0 + way * clampf(ship._len * 0.6, 7.0, 16.0)
	if not Pilot._way_of(self).is_empty():
		# По дороге капитана смотрят до её поворота: дальше прямо всё равно не пойдут, а берег за поворотом уводил с дороги к другому берегу.
		far = minf(far, maxf(G.flat((Pilot._way_of(self)[0] as Vector3) - ship.global_position).length(), ship._len))
	var here := _deep(Vector3.ZERO, 0.0)
	if ship.pilot and not Pilot._way_of(self).is_empty() and _rams(fw, way):
		s.lee = true  # паруса долой, дальше шестами
		_alt = INF
		ship.pilot.seize()
		return want
	s.lee = here >= need and (_deep(fw, ship._len * 0.5 + 6.0 + way * 5.0, 4.0) < need or _planks(fw, ship._len * 0.5 + 4.0 + way * 4.0))
	if here < need:
		return _brink(want, fw, here, way)
	if _clear(want, far) >= need:
		_alt = INF
		return want
	if _alt != INF and _clear(_alt, far) >= need and _sails_to(_alt):
		return _alt
	# Сперва туда, куда несут паруса, но не назад; потом против ветра на вёслах, если есть кому грести: носом к ветру под парусами судно стоит.
	for n in range(1, 24):
		var row := n > 8
		var i := n - 8 if row else n
		if n == 2 and _board_t > 0.0:
			# На этом галсе мелко, и чуть в стороне тоже: ложатся на другой. Уваливать дальше - терять всё, что вышли к ветру.
			var w := Vehicle.wind_dir()
			var other := wrapf(atan2(w.x, w.z) - _wide() * _board, -PI, PI)
			if _clear(other, far) >= need:
				_board = -_board
				_board_t = 38.0 + ship._len * 1.5
				_alt = INF
				return other
		# Сперва в ту сторону, куда нос уже смотрит.
		var near := 1.0 if angle_difference(want, ship.global_rotation.y) >= 0.0 else -1.0
		for side: float in [near, -near]:
			var yaw := wrapf(want + side * i * 0.2, -PI, PI)
			if _clear(yaw, far) < need or not _sails_to(yaw, row):
				continue
			if _alt == INF and G.sky.time - _cried > 0.02:
				_cried = G.sky.time
				G.say(Lang.t("%s: впереди мелко, беру левее") % m.name if side > 0.0 else Lang.t("%s: впереди мелко, беру правее") % m.name)
			_alt = yaw
			return yaw
	# Дорогу капитан промерил, а паруса по ней не несут: не бросают рейс посреди протоки, а ведут шестами.
	if ship.pilot and not Pilot._way_of(self).is_empty() and ship.pilot.beg():
		s.lee = true
		_alt = INF
		return want
	s.go = false
	_alt = INF
	G.say(Lang.t("%s: кругом мель, дальше не пойдём! Ложимся в дрейф") % m.name, "bad")
	return want


## Уже на мелком, но ещё на плаву: к берегу и к мосткам на нём не прут, а берут ближайший курс, где не мельче, чем здесь. Такого для
## парусов нет - по дороге капитана ведут шестами. На грунте или мимо дороги выводит Pilot или паруса, как придётся.
func _brink(want: float, fw: Vector3, here: float, way: float) -> float:
	_alt = INF
	if here < ship.draft() + 0.05 or Pilot._way_of(self).is_empty():
		return want
	var far := ship._len * 0.5 + 5.0 + way * 4.0
	var road := Pilot._way_of(self)
	if road.size() == 1:
		far = minf(far, G.flat((road[0] as Vector3) - ship.global_position).length())  # за местом, куда идут, и берег, и причал
	var free := func(d: Vector3) -> bool: return _deep(d, far, 3.0) >= here - 0.1 and not _planks(d, far)
	s.lee = not free.call(fw)
	for i in 12:
		for side: float in [1.0, -1.0]:
			var yaw := wrapf(want + side * i * 0.2, -PI, PI)
			if _sails_to(yaw, false) and free.call(Vector3(-sin(yaw), 0, -cos(yaw))):
				if s.lee and absf(angle_difference(ship.global_rotation.y, yaw)) > 0.9 and ship.pilot and ship.pilot.beg():
					return want  # под берегом круто не развернуться
				_alt = yaw if i > 0 else INF
				return yaw
	if ship.pilot and ship.pilot.beg():
		s.lee = true
	return want


## Самое мелкое место на этом курсе и чуть по сторонам от него.
func _clear(yaw: float, far: float) -> float:
	var d := Vector3(-sin(yaw), 0, -cos(yaw))
	if _planks(d, far):
		return -1.0
	return minf(_deep(d, far), minf(_deep(d.rotated(Vector3.UP, 0.2), far), _deep(d.rotated(Vector3.UP, -0.2), far)))


## Стоит ли на этом пути что-то над водой: мостки, причал, мост, валун. Корпус широк, поэтому смотрят от обоих бортов.
func _planks(d: Vector3, far: float) -> bool:
	var p := ship.global_position
	var l := G.water.level(p)
	if l < -900.0:
		return false
	var way := Pilot._way_of(self)
	if way.size() == 1:
		far = minf(far, G.flat((way[0] as Vector3) - p).length())  # за местом, куда идут, причал и есть
	if far < 0.5:
		return false
	# Весь корпус, а не лучи: между сваями луч проходит, а борта нет.
	if _hull == null:
		_hull = PhysicsShapeQueryParameters3D.new()
		_hull.shape = BoxShape3D.new()
		_hull.collision_mask = Pilot.STILL
	(_hull.shape as BoxShape3D).size = Vector3(ship._wide + 0.5, 1.7, far)
	_hull.transform = Transform3D(Basis(Vector3.UP, atan2(-d.x, -d.z)), Vector3(p.x, l + 0.5, p.z) + d * far * 0.5)
	if Time.get_ticks_msec() > _own_at:
		# Короб начинается от середины судна, а в ней его собственные двери и крышки пушечных портов: это не стена.
		_own_at = Time.get_ticks_msec() + 5000
		var own: Array[RID] = []
		for o: Node in ship.find_children("*", "CollisionObject3D", true, false):
			own.append((o as CollisionObject3D).get_rid())  # у брига таких десятки: в счёт задетого им не место, иначе за ними не видно чужого
		_hull.exclude = own
	for h: Dictionary in ship.get_world_3d().direct_space_state.intersect_shape(_hull, 4):
		if not ship.is_ancestor_of(h.collider):
			return true
	return false


var _hull: PhysicsShapeQueryParameters3D = null
var _own_at := 0  # мс: когда снова пересчитать, что на судне своё


## Доски прямо по ходу, ближе, чем судно встанет. Смотрят и по носу, и туда, куда его несёт на самом деле: на повороте это не одно и то же.
func _rams(fw: Vector3, way: float) -> bool:
	var go := ship.linear_velocity * Vector3(1, 0, 1)
	var far := ship._len * 0.5 + 2.0
	return _planks(fw, far + way * 4.0) or go.length() > 0.4 and _planks(go.normalized(), far + go.length() * 4.0)


## Пускает ли туда ветер: на вёслах - куда угодно.
func _sails_to(yaw: float, row := true) -> bool:
	if ship.rig.spars.is_empty() or row and _can_row():
		return true
	var w := Vehicle.wind_dir()
	return absf(angle_difference(atan2(w.x, w.z), yaw)) > _wide() - 0.1


## Самое мелкое место на этом пути.
func _deep(dir: Vector3, far: float, step := 0.0) -> float:
	var least := INF
	var at := [0.4, 0.7, 1.0] if far > 0.0 else [0.0]
	if step > 0.0:
		# Под самым носом меряют часто: между редкими замерами прячется бугор.
		var n := maxi(3, ceili(far * 0.7 / step))
		at = range(n + 1).map(func(i: int) -> float: return 0.3 + 0.7 * i / n)
	for k: float in at:
		var p := ship.global_position + dir * far * k
		var l := G.world.water_level(p.x, p.z)
		least = minf(least, l - G.world.top(p.x, p.z) if l > -900.0 else -1.0)
	return least


## Судно стоит носом у ветра и руля не слушается: матросы выносят кливер на ветер, и нос уваливает.
func _pay_off(off: float, dt: float) -> void:
	# Паруса убраны из-за мели под носом: довернуть надо до конца, хода у судна нет и руль не поможет.
	# Смотрит круче к ветру, чем может идти: паруса полощут, хода нет. Кливер выносят на ветер, и он отжимает нос.
	var pinch := not _sails_to(ship.global_rotation.y)
	if absf(off) < (0.04 if s.lee else 0.10 if pinch else 0.35) or -ship.linear_velocity.dot(ship.global_basis.z) > 1.2 or ship.rig.spars.is_empty() or ship.stuck:
		return
	var want := signf(off) * clampf(0.09 - ship._len * 0.0008, 0.03, 0.08) * clampf(s.pace(ship), 0.3, 1.0)
	ship.apply_torque(Vector3.UP * ship.mass * ship._len * ship._len / 12.0 * clampf(want - ship.angular_velocity.y, -0.05, 0.05) * 6.0)


var _moan := -9.0  # когда жаловался, что не отойти


## Завезти верп по фарватеру до первого поворота; подтянулись, а простора ещё нет - завозят снова. false - нечем или некому.
func _kedge_out() -> bool:
	var c := ship.global_position
	var lane := ship.pilot.lane
	var to: Vector3 = lane[0][0]
	for q: Array in lane:
		var d := G.flat((q[0] as Vector3) - c)
		if d.length() > 70.0 or d.length() > ship._len * 0.5 and d.normalized().dot(G.flat(to - c).normalized()) < 0.8:
			break
		to = q[0]
	var there := ((to - c) * Vector3(1, 0, 1)).normalized()
	if is_instance_valid(ship.kedge):
		if ship.kedge.serves(there):
			return true
		ship.kedge._end("")
	var no := Kedge.start(s, there)
	if no == "":
		if ship.kedge.fast and G.player.deck == ship:
			G.say(Lang.t("%s: заводим канат туда, где есть за что взяться, и вытягиваемся") % m.name)
		return true
	if G.player.deck == ship and G.sky.time - _moan > 0.05:
		_moan = G.sky.time
		G.say(Lang.t("%s: своим ходом не отойти, %s. Стоим") % [m.name, no], "bad")
	return false


## Держат ли судно руки: у борта с шестами или на палубе у каната верпа. Пока люди идут к месту, а шлюпка завозит верп, оно стоит.
func _hauled(_dt: float) -> bool:
	if ship._len >= 24.0:
		ship.rig.slack()
		if not is_instance_valid(ship.kedge) and not _kedge_out():
			ship.pilot._fail("верп не завезти", 45.0)  # подтянулись к верпу, а завезти его дальше нечем
			return false
		return ship.kedge.ready()
	if DeckLine.able(ship) == 0:
		return true  # на борту один рулевой, он и толкает
	ship.rig.slack()
	var l := DeckLine.hold(ship, "pole", ship.pilot.shove)
	l.draw()
	return l.count() > 0 or Time.get_ticks_msec() - l.since > 20000


## Матрос: паруса по ветру, вода за борт, доски в пробоины.
func _sailor(q: Person, dt: float) -> void:
	q.state = "idle"
	var fw := Vector3(0, 0, -1)
	if _common(q, dt, ["rig"]):
		return
	var set_: Array = ship.rig.trim()
	var w: Vector3 = set_[0]
	# Чем меньше рук, тем дольше тянут снасти.
	dt *= s.pace_now(ship)
	for p: Build.Piece in set_[1]:
		if not p.data.has("sail"):
			continue
		var up := float(p.data.get("up", 0.0))
		var want := _cloth(p)
		if absf(up - want) > 0.02:
			p.data.up = move_toward(up, want, dt * 0.12)
			task = "bail"
			q.state = "work"
		if p.fix == "yard":
			p.data.turn = move_toward(float(p.data.get("turn", 0.0)), set_[2].get(p, 0.0), dt * 0.25)
		elif p.fix == "boom" or p.data.get("role", "") == "stay":
			# Шкот: чем острее к ветру, тем туже.
			var k := clampf(0.5 + w.normalized().dot(fw) * 0.5, 0.0, 1.0)
			p.data.sheet = move_toward(float(p.data.get("sheet", 0.5)), lerpf(0.16, 1.15, k), dt * 0.2)


## Кок: сырое превращает в обед для всей команды.
func _cook(q: Person, dt: float) -> void:
	q.state = "work"
	task = "cook"
	_fix -= dt
	if _fix > 0.0:
		return
	_fix = 14.0 / s.pace(ship)
	var b := G.player.bag
	var mine := G.player.deck == ship
	var g := Galley.of(ship)
	if g:
		if not Galley.cook(g, func(id: String) -> int: return Hold.count(ship, id) + s.count(id), func(id: String) -> void:
				if not Hold.take(ship, id):
					s.store[id] = s.count(id) - 1) and Galley.count(g) == 0 and G.rng.randf() < 0.12:
			G.say(Lang.t("%s: готовить не из чего, %s") % [m.name, Lang.t("нет дров") if int(g.data.fuel) <= 0 and Hold.food(ship) > 0 else Lang.t("в тюках нет еды")], "bad")
		if mine and G.player.food < 45.0 and Galley.count(g) > 0 and G.rng.randf() < 0.3:
			G.say(Lang.t("%s: обед готов, бери в кубрике") % m.name)
		return
	if G.rng.randf() < 0.05:
		G.say(Lang.t("%s: поставь камбуз, тогда будет горячее") % m.name)


## Артиллерист заряжает и бьёт по приказу или по налётчикам на берегу.
func _gunner(q: Person, dt: float) -> void:
	q.state = "work"
	task = "bail"
	_fix -= dt
	for p in ship.battery.guns:
		if not p.data.get("load", false):
			if _fix < 0.0:
				_fix = 5.0 / s.pace(ship)
				var b := G.player.bag
				var took := Stock.charge(ship, p)  # из ближнего кранца - быстро, из трюма - пока сбегают
				if took > 0.0:
					_fix = took / s.pace(ship)
					p.data.load = true
				elif s.count("gunpowder") >= 2 and s.count("stone") >= 1:
					s.spend({"gunpowder": 2, "stone": 1})
					p.data.load = true
				elif b.count("gunpowder") >= 2 and b.count("stone") >= 1:
					b.take("gunpowder", 2)
					b.take("stone", 1)
					p.data.load = true
				if p.data.get("load", false):
					ship.battery.loaded(p)
			return


const MOUTH := Vector3(0, 0.17, -1.05)  # дуло пушки в её осях


## Залп идёт раскатом: пушки бьют одна за другой, а не разом.
static func _bang(v: Vehicle, p: Build.Piece, wait: float) -> void:
	if wait > 0.0:
		await G.tree.create_timer(wait).timeout
	if not is_instance_valid(v) or not p in v.parts:
		return
	var m := v.battery.lay.barrel(p)
	G.snd.at("boom", m[0], 6.0)
	G.folk.cannonade.muzzle(m[0], m[1])
	Shot.fire(m[0], m[1] * Gunlaying.SPEED, "ball", 260.0, null).mine = v.folk == "" and G.folk.fleet.of(v) != null and G.folk.fleet.of(v).host == null
	RaftGun.recoil(v, m[0], m[1])
	v.battery.recoil(p)


## Залп по тому, на что смотрит игрок: пушки того борта наводят по дальности, поворачивают, сколько пускает люк, и бьют раскатом. Закрытые
## люки сперва открывают. to - уже найденная цель, если стреляет вся эскадра. Подробности залпа остаются в last.
func fire_all(to := {}) -> int:
	if to.is_empty():
		to = Gunlaying.sight(G.player.eye(), G.player.look(), G.player.deck if is_instance_valid(G.player.deck) else ship)
	var no := s.plunder.hush(to) if s != null else ""
	if no != "":
		last = {"n": 0, "wait": 0, "no": no}  # по мирному судну без уговора не бьют
		return 0
	var was := ship.battery.facing
	last = ship.battery.salvo(to, G.player.look(), Complement.salvo(s, ship))
	last.far = to.far
	if ship.battery.facing != was and s != null:
		s._posts()  # бьёт другой борт: люди переходят к его пушкам
	if int(last.held) > 0:
		G.say(Lang.t("Людей мало: бьют %d пушек из %d") % [last.n, int(last.n) + int(last.held)], "bad")
	return last.n


var last := {}  # чем кончился последний приказ стрелять, см. Battery.salvo
