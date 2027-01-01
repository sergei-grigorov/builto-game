class_name Skipper
extends Node
## Чужое судно в море: торговец идёт своей дорогой и останавливается, если окликнуть; пират гонится, встаёт бортом и палит.

const SPEED: Dictionary = {"trader": 3.4, "pirate": 5.0}

var kind := "trader"
var home: Seas
var v: Vehicle
var gone := false
var men: Array[Person] = []
var village: Dictionary = {}
var _way := Vector3.FORWARD
var _t := 0.0
var _gun := 9.0
var _wait := 0.0
var _said := false
var _close := 0.0
var raid: Raid = null  # сцепились бортами
var _life := 420.0
var plan := ""  # по какому чертежу судно
var model := ""  # вид встречного, см. Traders.stranger
var lane := {}  # путь торговца к ближайшему порту: {to, spot, way}
var wares := {"cloth": 8, "salt": 6, "rope": 8}  # что везёт
var chased := Vector3.ZERO  # за ним гонятся: уходит в эту сторону, см. Prize
var pace := 3.0  # и таким ходом
var held := false  # взяли на абордаж: судном правят другие
var robbed := false


## ship - судно, которое уже построил рабочий поток, см. Traders.raise.
func launch(at: Vector3, foe: Vehicle, ship: Vehicle = null) -> void:
	var to := (foe.global_position - at) * Vector3(1, 0, 1)
	_way = to.normalized().rotated(Vector3.UP, 0.25 if kind == "trader" else 0.1)
	if model == "":
		model = "cutter" if foe._len < 14.0 else "ketch" if kind == "trader" or foe._len < 20.0 else "brig"
	# Сразу по своей осадке, а не плюхается с высоты. Опускать уже стоящее нельзя: физика ещё кадр держит палубу на старой высоте,
	# и людей ставило бы на столько же выше досок.
	var pose := Transform3D(Basis.looking_at(_way, Vector3.UP), at + Vector3(0, 0.1 + minf(0.0, Traders.line(model) + 0.3), 0))
	v = Traders.stand(ship, pose) if ship else Traders.spawn(model, pose)
	v.folk = "sea"
	Magazine.dress(v)
	if kind == "pirate":
		for p in v.parts:
			if p.data.get("form", "") == "flag" or p.data.has("sail"):
				if p.data.has("sail"):
					p.data.sail.c = "4a4544"
				else:
					p.data.paint = "232124"
			elif p.data.get("form", "") in ["skin", "cap"]:
				p.data.paint = "3a322c" if p.data.form == "skin" else "8a3626"
	var near := G.folk.around(at, 6, true)
	var style: String = near[0].style if not near.is_empty() else "wood"
	village = {"id": "sea%d" % (randi() & 0xffff), "p": at, "style": style, "name": Lang.t("Торговое судно") if kind == "trader" else Lang.t("Пираты"), "pop": 9, "done": ["fire", "house", "smith"], "plots": [], "knows": {"iron": true, "glass": true, "ship": true}, "rep": 12 if kind == "trader" else -60, "born": true, "work": 0.0, "last": G.sky.time, "queue": [], "fire": at, "seen": true, "stock": {}, "coins": 160 + randi() % 200, "quest": {}, "stock_day": -1, "a0": 0.0}
	if kind == "pirate":
		village.nation = "corsair"
	_man([0, 1, 2, 3])


## Команда на палубе: who - номера людей, у каждого своё место.
func _man(who: Array) -> void:
	for i: int in who:
		var b := Deckhand.new()
		b.ship = v
		b.at = Mate.on_deck(v, Vector3([0.0, 0.8, -0.8, 0.5][i], 0, [0.36, 0.06, -0.10, -0.26][i] * v._len))
		b.helm = i == int(who[0])
		if not b.helm:
			b.at = Mate.beside(v, b.at)
		var q := Brain.spawn(village, i, "trader" if kind == "trader" else "hunter", v.global_position, b)
		men.append(q)
	if kind == "trader":
		G.folk.dockside.guide(self, model)


func save() -> Dictionary:
	var own := village.duplicate()
	own.erase("crew")
	own.erase("plan")
	return {"at": v.global_position, "kind": kind, "model": model, "village": own.duplicate(true), "life": _life, "said": _said, "wares": wares.duplicate(), "robbed": robbed, "men": men.filter(func(q: Variant) -> bool: return is_instance_valid(q) and not (q as Person).dead).map(func(q: Person) -> int: return q.index)}


## После загрузки: то же судно, те же люди, что были живы.
func resume(ship: Vehicle, d: Dictionary) -> void:
	v = ship
	kind = d.kind
	model = d.model
	village = d.village
	_life = maxf(60.0, float(d.life))
	_said = d.said
	wares = d.get("wares", wares)
	robbed = d.get("robbed", false)
	_way = (-v.global_basis.z * Vector3(1, 0, 1)).normalized()
	if (d.men as Array).is_empty():
		_leave()
		return
	_man(d.men)


func _physics_process(dt: float) -> void:
	if gone or not is_instance_valid(v):
		gone = true
		return
	_life -= dt
	var foe := Seas.mine()
	var me: Vector3 = foe.global_position if foe else G.player.global_position
	var to := (me - v.global_position) * Vector3(1, 0, 1)
	var far := to.length()
	if far > maxf(330.0, Rim.sight() * 1.5) or _life < 0.0 and far > Rim.sight():
		_leave()
		return
	if v.sunk or v.lost or v.water > v._room * 0.75 or v.global_basis.y.y < 0.3:
		_lost()
		return
	village.p = v.global_position
	village.fire = v.global_position
	if held:
		return
	var sp: float = SPEED[kind]
	if raid:
		if raid.tick(dt):
			_away(raid.foe)
			raid = null
		return
	var way := _way
	if kind == "trader":
		if _wait > 0.0:
			_wait -= dt
			sp = 0.0
		# Идёт не куда глаза глядят, а в порт.
		if lane.has("way") and not (lane.way as Array).is_empty():
			var o := ((lane.way[0] as Vector3) - v.global_position) * Vector3(1, 0, 1)
			if o.length() < 16.0 and (lane.way as Array).size() > 1:
				(lane.way as Array).pop_front()
			elif o.length() > 1.0:
				way = o.normalized()
				_way = way
		if chased != Vector3.ZERO:
			way = chased.normalized()
			sp = pace
			_wait = 0.0
		if far < 85.0 and not _said:
			_said = true
			G.say(Lang.t("Торговое судно. Посмотри на него и окликни: остановятся и поторгуют"), "ok")
	else:
		way = _hunt(foe, to, far, dt)
		if far < 24.0:
			sp = clampf(foe.linear_velocity.length() if foe else 0.0, 1.0, 4.5)
	# Мель и берег впереди: отворачивает. От погони бежит по глубокой воде: сядет на мель - возьмут наверняка.
	var ahead := v.global_position + way * (v._len * 0.5 + 26.0)
	var deep := -3.5 if chased == Vector3.ZERO else -6.0
	if G.world.height(ahead.x, ahead.z) > deep:
		for a: float in [0.6, -0.6, 1.3, -1.3, 2.2]:
			var w := way.rotated(Vector3.UP, a)
			var p := v.global_position + w * (v._len * 0.5 + 26.0)
			if G.world.height(p.x, p.z) < deep:
				way = w
				if kind == "trader":
					_way = w
				break
	_steer(way, sp, dt)


func _steer(way: Vector3, sp: float, dt: float) -> void:
	var fw := (-v.global_basis.z * Vector3(1, 0, 1)).normalized()
	var turn := clampf(fw.signed_angle_to(way, Vector3.UP), -1.0, 1.0)
	if not G.terrain.loaded(v.global_position) or v.freeze:
		# За краем подгруженного мира судно просто скользит по воде.
		v.global_rotation.y += turn * 0.25 * dt
		v.global_position += fw * sp * dt
		return
	v.moored = false
	v.angular_velocity.y = lerpf(v.angular_velocity.y, turn * 0.34, dt * 1.5)
	var want := fw * sp * (1.0 - 0.4 * absf(turn))
	# Лёг в дрейф - держится на месте, а не уходит по ветру от того, кто его окликнул.
	v.apply_central_force((want - v.linear_velocity * Vector3(1, 0, 1)) * v.mass * (0.7 if sp > 0.0 else 3.5))


## Пират: догоняет, встаёт бортом и бьёт залпами, вплотную тащит груз.
func _hunt(foe: Vehicle, to: Vector3, far: float, dt: float) -> Vector3:
	if foe == null:
		return _way
	var d := to.normalized()
	var way := d
	if far < 34.0:
		# Параллельным курсом.
		way = (-foe.global_basis.z * Vector3(1, 0, 1)).normalized()
		way = (way + d * clampf((far - 20.0) * 0.05, -0.8, 0.8)).normalized()
	_gun -= dt
	if far < 60.0 and _gun < 0.0:
		var side := v.global_basis.x
		if absf(side.dot(d)) > 0.75:
			_gun = 11.0
			_volley(signf(side.dot(d)), foe, far)
	if far < 15.0 + foe._wide * 0.5:
		_close += dt
		if _close > 14.0:
			_close = 0.0
			raid = Raid.new(self, foe)
	else:
		_close = maxf(0.0, _close - dt)
	return way


func _volley(side: float, foe: Vehicle, far: float) -> void:
	var y := 1.6
	for p in v.parts:
		if p.data.get("form", "") == "deck":
			y = maxf(y, p.xf.origin.y + 0.5)
	for i in 2 if v._len < 14.0 else 3:
		var x := (i - 1) * v._len * 0.18
		var from := v.global_transform * Vector3(side * (v._wide * 0.5 + 0.7), y, x)
		var to := foe.global_position + foe.global_basis.z * G.rng.randf_range(-0.35, 0.35) * foe._len + Vector3(0, G.rng.randf_range(0.2, 2.4), 0)
		var fly := far / 46.0
		var vel := (to - from) / fly + Vector3(0, 4.9 * fly, 0) + foe.linear_velocity
		vel += Vector3(G.rng.randf_range(-1, 1), G.rng.randf_range(-0.6, 0.6), G.rng.randf_range(-1, 1)) * 2.0
		get_tree().create_timer(0.35 * i).timeout.connect(func() -> void:
			if is_instance_valid(v):
				Shot.fire(from, vel, "ball", 200.0, v)
				G.snd.at("boom", from, 4.0)
				Fx.dust(from, 2.2, Color("d8d4cc")))


## После абордажа: отцепились и уходят прочь.
func _away(foe: Vehicle) -> void:
	kind = "trader"
	_said = true
	_wait = 0.0
	if is_instance_valid(foe):
		_way = -(foe.global_position - v.global_position).normalized() * Vector3(1, 0, 1)
	_life = 20.0


## Окликнули: торговец ложится в дрейф и говорит с игроком.
func talk() -> void:
	_wait = 120.0
	for q in men:
		if is_instance_valid(q) and not q.dead:
			G.hud.open("talk", q)
			return


func _lost() -> void:
	if gone:
		return
	gone = true
	G.say(Lang.t("Судно пиратов идёт ко дну! Собирай, что всплыло") if kind == "pirate" else Lang.t("Чужое судно тонет"), "ok" if kind == "pirate" else "bad")
	for i in 3:
		G.loose.drop(Seas.loot(), v.global_position + Vector3(G.rng.randf_range(-4, 4), 1.2, G.rng.randf_range(-4, 4)))
	if raid:
		# Что успели награбить, всплывает вместе с ними.
		if not raid.loot.is_empty():
			G.game.drop_sack(v.global_position + Vector3(0, 1.6, 0), raid.loot.map(func(e: Array) -> Dictionary: return {"id": e[0], "n": int(e[1])}))
		raid._over()
		raid = null
	for q in men:
		if is_instance_valid(q) and not q.dead and not Boarding.hidden(q.global_position):
			Raid.overboard(q, v)
	_men_off()


func _leave() -> void:
	gone = true
	_men_off()
	if kind == "trader" and G.folk.dockside.adopt(self):
		return
	v.lost = true
	v.queue_free()


func _men_off() -> void:
	for q in men:
		if is_instance_valid(q) and q.brain and not q.brain is Raid.Swimmer:
			q.brain.done = true
			q.brain.ghost = true


## Человек на чужой палубе.
class Deckhand:
	extends Brain
	var ship: Vehicle
	var at := Vector3.ZERO
	var helm := false
	var raid: Raid = null
	var bag: Array = []  # что несёт: [что, сколько]
	var beat := 0.0
	var dig := 0.0
	var look := 0.0
	var idle := 0.0
	var post := Vector3.INF  # его место на палубе: сделал дело и вернулся
	var rail := Vector3.INF  # откуда тянет канат и полезет на чужое судно
	var _to := Vector3.INF
	var _way: Array = []

	func hurt(_q: Person, _who: Node3D) -> void:
		if raid:
			raid.fight = true

	func stay(q: Person) -> void:
		q.global_position = ship.global_transform * at
		q.velocity = Vector3.ZERO
		q.state = "idle"

	## Перелезть на другое судно: через борт там, где оба судна рядом. Против носа или кормы длинного судна у короткого борта
	## нет, и человек срывался между ними в воду.
	func cross(q: Person, to: Vehicle, p: Vector3) -> void:
		var from := ship
		ship = to
		at = Mate.beside(to, Mate.on_deck(to, p))
		_to = Vector3.INF
		post = at
		var e := 1.0 if (from.global_transform.affine_inverse() * to.global_position).x >= 0.0 else -1.0
		var z := abreast(from, to, (from.global_transform.affine_inverse() * q.global_position).z)
		var a := from.global_transform * _rail(from, e, z)
		var o := to.global_transform.affine_inverse() * a
		var b := to.global_transform * _rail(to, signf(o.x), clampf(o.z, -to._len * 0.38, to._len * 0.38))
		Boarding.walk(q, [a, b, to.global_transform * at], to)

	static func _rail(s: Vehicle, e: float, z: float) -> Vector3:
		return Vector3(e * minf(s._wide * 0.46, Freight.side_x(s, z)), Freight.brim(s, z) + 0.1, z)

	## Ближайшее к z место у борта from, против которого есть борт to.
	static func abreast(from: Vehicle, to: Vehicle, z: float) -> float:
		var inv := from.global_transform.affine_inverse()
		var a := (inv * (to.global_transform * Vector3(0, 0, -to._len * 0.34))).z
		var b := (inv * (to.global_transform * Vector3(0, 0, to._len * 0.34))).z
		return clampf(clampf(z, minf(a, b), maxf(a, b)), -from._len * 0.38, from._len * 0.38)

	## Дойти по палубе. true - на месте.
	func go(q: Person, to: Vector3, dt: float, pace := 1.6) -> bool:
		if _to.distance_to(to) > 0.6:
			_to = to
			_way = Berth.way(ship, at, to)
		stay(q)
		if _way.is_empty():
			return true
		var d: Vector3 = (_way[0] as Vector3) - at
		if d.length() <= pace * dt:
			at = _way.pop_front()
		else:
			at += d.normalized() * pace * dt
		if G.flat(d).length() > 0.05:
			var w := ship.global_basis * d
			q._yaw = lerp_angle(q._yaw, atan2(-w.x, -w.z), 1.0 - exp(-dt * 8.0))
		q.global_position = ship.global_transform * at
		q.state = "walk"
		return false

	func drive(q: Person, dt: float) -> Array:
		if not is_instance_valid(ship) or ship.lost:
			done = true
			return [Vector3.ZERO, 0.0]
		if raid:
			raid.hand(self, q, dt)
			return [Vector3.INF, 1.6 if q.state == "walk" else 0.0]
		if post == Vector3.INF:
			post = at
		task = ""
		if ship.side_ladder and ship.side_ladder.deckhand(self, q, dt) or at.distance_to(post) > 0.3 and not go(q, post, dt):
			return [Vector3.INF, 1.6 if q.state == "walk" else 0.0]
		q.global_position = ship.global_transform * at
		q._yaw = ship.global_rotation.y
		q.velocity = Vector3.ZERO
		q.state = "work" if helm else "idle"
		task = "helm" if helm else ""
		return [Vector3.INF, 0.0]
