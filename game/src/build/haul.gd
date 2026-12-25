class_name Haul
## Тяжёлое на плечо не взвалить: тюк, ящик и сундук тащат волоком на верёвке, бочонок кладут набок и катят перед собой.
## Чем больше вес, тем медленнее шаг и быстрее уходят силы.

const LEASH := 1.9  # длина верёвки до груза
const SLIP := 4.6  # дальше верёвка выскальзывает из рук
const PUSH := 1.15  # бочонок катится на таком расстоянии перед ногами

static var now: LooseItem = null  # что сейчас тащат или катят


static func busy() -> bool:
	return is_instance_valid(now) and not now.is_queued_for_deletion() and now.towed


static func rolls(id: String) -> bool:
	return id in ["keg", "powderkeg"]


## Не поднять: вместе с рюкзаком выходит больше, чем человек унесёт.
static func heavy(st: Dictionary) -> bool:
	return G.player.bag.weight() + Items.weight(st) > Bag.LIMIT


## Скорость с таким грузом, м/с.
static func pace(b: LooseItem) -> float:
	var w := Cargo.weight(b.st)
	if b.rolled:
		return clampf(3.4 - w * 0.008, 1.5, 3.2)
	return clampf(2.7 - w * 0.0075, 0.55, 2.4)


## Насколько груз держит самого игрока: 0 - идёт как шёл, 1 - верёвка натянута до предела.
static func holds(p: Player, dir: Vector3) -> float:
	if not busy() or now._wet or now.st.id == "lograft":
		return 0.0
	var to := (now.global_position - p.global_position) * Vector3(1, 0, 1)
	if now.rolled:
		return 1.0 if dir.dot(to.normalized()) > 0.3 and to.length() < 0.75 else 0.0
	return clampf((to.length() - now.size().x * 0.5 - LEASH) / 1.1, 0.0, 1.0) if dir.dot(to) < 0.0 else 0.0


static func acts(a: Acts, b: LooseItem) -> void:
	if b.towed:
		a.list.push_front(Acts.act(Lang.t("Отпустить"), "keg" if b.rolled else "rope", "take", 0.2, b.let_go))
		return
	var id: String = b.st.id
	if rolls(id):
		if absf(b.global_basis.y.y) < 0.6:
			a.list.append(Acts.act(Lang.t("Поставить на дно"), id, "take", 0.5, func() -> void: stand(b)))
		var act := Acts.act(Lang.t("Катить"), id, "take", 0.4, func() -> void: start(b))
		if heavy(b.st):
			a.list.push_front(act)
		else:
			a.list.append(act)
		return
	if Cargo.weight(b.st) < 40.0 and not heavy(b.st):
		return
	var act := Acts.act(Lang.t("Тащить волоком"), "rope", "take", 0.5, func() -> void: start(b))
	if heavy(b.st):
		a.list.push_front(act)
	else:
		a.list.append(act)


## Взяться за груз. Волоком без верёвки не выйдет.
static func start(b: LooseItem) -> bool:
	if not is_instance_valid(b) or b.is_queued_for_deletion():
		return false
	if not rolls(b.st.id) and G.player.bag.count("rope") == 0:
		G.say(Lang.t("Тяжело, %d кг: нужна верёвка, волоком дотащишь") % int(Cargo.weight(b.st)), "bad")
		return false
	b.rolled = rolls(b.st.id)
	b.tow()
	now = b
	if b.rolled:
		b.global_position.y += 0.05
		G.snd.at("thud", b.global_position, -10.0)
	else:
		G.snd.at("place_wood", b.global_position, -8.0)
	return true


## Забрать груз с места: лёгкий - на плечо, тяжёлый ложится рядом, и его сразу волокут или катят.
static func take(a: Acts, st: Dictionary, from: Vector3) -> bool:
	if not heavy(st):
		return a.shoulder(st)
	if not rolls(st.id) and G.player.bag.count("rope") == 0:
		G.say(Lang.t("Тяжело, %d кг: нужна верёвка, волоком дотащишь") % int(Cargo.weight(st)), "bad")
		return false
	var p := G.player.global_position
	var at := p + (from - p).normalized() * 1.2
	at.y = maxf(from.y, G.world.surface(at.x, at.z, p.y + 1.0) + G.loose.size_of(st).y * 0.5) + 0.05
	return start(G.loose.spawn(st, Transform3D(Basis(Vector3.UP, G.player.yaw), at), Vector3.ZERO))


static func stand(b: LooseItem) -> void:
	if not is_instance_valid(b):
		return
	b.let_go()
	var p := b.global_position
	b.global_transform = Transform3D(Basis(Vector3.UP, G.player.yaw), Vector3(p.x, p.y - b.size().x * 0.5 + b.size().y * 0.5 + 0.04, p.z))
	b.linear_velocity = Vector3.ZERO
	b.angular_velocity = Vector3.ZERO
	b.wake()
	G.snd.at("thud", p, -8.0)


## Каждый кадр, пока груз в руках. false - выпустили.
static func step(b: LooseItem, dt: float) -> bool:
	var p := G.player
	if p.vehicle or p.mount or p.rest != "" or p.climbing or absf(p.global_position.y - b.global_position.y) > 3.0:
		return false
	return _roll(b, p, dt) if b.rolled else _pull(b, p, dt)


static func _tired(b: LooseItem, p: Player, v: float, dt: float) -> void:
	if v > 0.25:
		p.energy = maxf(0.0, p.energy - dt * Cargo.weight(b.st) * (0.006 if b.rolled else 0.014))
		if p.energy <= 0.5:
			G.say(Lang.t("Сил больше нет: передохни"), "bad")
			b.let_go()


static func _pull(b: LooseItem, p: Player, dt: float) -> bool:
	var hand := p.global_position + Vector3(0, 0.82, 0)
	var nose := b.global_transform * Vector3(b.size().x * 0.5 * signf((hand - b.global_position).dot(b.global_basis.x) + 0.001), b.size().y * 0.1, 0)
	var to := hand - nose
	var flat := to * Vector3(1, 0, 1)
	var l := flat.length()
	if l > SLIP:
		G.say(Lang.t("Верёвка выскользнула из рук"), "bad")
		return false
	b.line(nose, hand)
	if l < LEASH:
		return true
	b.wake()
	var d := flat / l
	var top := minf(pace(b) * (2.2 if b._wet else 1.0), (l - LEASH) * 4.0)
	b.linear_velocity = Vector3(lerpf(b.linear_velocity.x, d.x * top, dt * 7.0), minf(b.linear_velocity.y, 1.2), lerpf(b.linear_velocity.z, d.z * top, dt * 7.0))
	# Кочка под передним краем: груз приподнимается, а не упирается.
	var got := G.flat(b.global_position - b.last).length() / maxf(dt, 0.001)
	if top > 0.4 and got < top * 0.25 and not b._wet:
		b.linear_velocity.y = 1.5
	var f := b.global_basis.x * Vector3(1, 0, 1) * signf(b.global_basis.x.dot(d) + 0.001)
	b.angular_velocity.y = lerpf(b.angular_velocity.y, f.signed_angle_to(d, Vector3.UP) * 3.0, dt * 6.0)
	_tired(b, p, got, dt)
	b.gone += got * dt
	if b.gone > 0.9:
		b.gone = 0.0
		G.snd.at("rub", b.global_position, -9.0)
		Fx.dust(b.global_position - d * b.size().x * 0.4 - Vector3(0, b.size().y * 0.4, 0), 0.35, Color("b09a78"))
	return true


static func _roll(b: LooseItem, p: Player, dt: float) -> bool:
	var f := Vector3(-sin(p.yaw), 0, -cos(p.yaw))
	var s := Vector3(cos(p.yaw), 0, -sin(p.yaw))
	var v := (b.global_position - p.global_position) * Vector3(1, 0, 1)
	if v.length() > 2.9 or v.dot(f) < -0.6:
		G.say(Lang.t("Бочонок укатился из рук"), "bad")
		return false
	b.wake()
	var r := b.size().x * 0.5
	var ahead := PUSH - v.dot(f)
	var run := clampf(ahead * 9.0, 0.0, pace(b)) if p.stick.length() > 0.1 else 0.0
	var side := clampf(-v.dot(s) * 6.0, -1.6, 1.6)
	var to := f * run + s * side
	b.linear_velocity = Vector3(lerpf(b.linear_velocity.x, to.x, dt * 9.0), b.linear_velocity.y, lerpf(b.linear_velocity.z, to.z, dt * 9.0))
	# Лежит на боку поперёк хода и вертится ровно настолько, насколько катится.
	var axis := b.global_basis.y.normalized()
	var want := s if axis.dot(s) >= 0.0 else -s
	var fix := axis.cross(want)
	if absf(axis.dot(want)) < 0.02:
		fix = f
	var go := G.flat(b.linear_velocity).dot(G.flat(f))
	b.angular_velocity = fix * 9.0 + Vector3.UP.cross(f) * go / r
	_tired(b, p, go, dt)
	b.gone += absf(go) * dt
	if b.gone > 1.3:
		b.gone = 0.0
		G.snd.at("rumble", b.global_position, -17.0)
	return true
