class_name Hawser
extends Node3D
## Верёвка в руках: один конец привязан к грузу, связке, плоту или шлюпке, другой у игрока. Место привязи выбирается один раз,
## когда взялся, и держится, пока не отпустят. Идёт игрок, плывёт или правит лодкой - груз тянется следом; встал и выбирает
## верёвку рука за рукой - груз подходит к нему рывками, а выбранное ложится бухтой в руку.

const FULL := 13.0  # вся верёвка
const LOST := 16.0  # дальше выскальзывает из рук
const REST := 2.6  # короче этого, просто подходя к грузу, не подбирают
const LEAST := 0.9
const CLOSE := 0.55  # груз у самых ног: выбирать больше нечего
const HAND := Vector3(0.13, -0.265, -0.50)  # где верёвка входит в руку, в осях взгляда
const REACH := 0.44  # на столько дальше берётся передняя рука
const BITS := 12  # из скольких кусков нарисована верёвка

static var _slick: PhysicsMaterial = null

var body: RigidBody3D = null
var knot := Vector3.ZERO  # где привязана, в осях груза
var out := 0.0  # сколько верёвки между рукой и грузом
var cargo := false  # тюк или сундук волоком: верёвка короткая
var hauling := false  # выбирает верёвку прямо сейчас
var _sea := 0.0  # какая доля груза на плаву
var _feel := 0.0
var _foot := Rect2()  # след груза на земле, в его осях
var _near := false
var _s := 0.0
var _turn := -1
var _strokes := 0  # перехватов с тех пор, как нажал
var _stuck := 0.0
var _gone := 0.0
var _last := Vector3.ZERO
var _was_slick := false
var _line: MultiMeshInstance3D
var _wrap: MeshInstance3D


static func title() -> String:
	return Lang.t("Притянуть")


func busy() -> bool:
	if not is_instance_valid(body) or body.is_queued_for_deletion():
		return false
	if body is LooseItem:
		return (body as LooseItem).towed
	var v := body as Vehicle
	return v != null and not v.lost and not v.sunk and v.stowed == null


# --- взяться и отпустить


## at - место, на которое смотрел. Без него берётся ближний к игроку край.
func take(b: RigidBody3D, at := Vector3.INF) -> void:
	if is_instance_valid(body) and body != b:
		drop()
	body = b
	cargo = b is LooseItem and (b as LooseItem).st.id != "lograft"
	_foot = _print(b)
	if at == Vector3.INF or not b.is_inside_tree():
		var q := b.global_transform.affine_inverse() * G.player.global_position
		var c := Vector2(q.x, q.z).clamp(_foot.position, _foot.end)
		at = b.global_transform * Vector3(c.x, 0.0, c.y)
	_bind(b.global_transform.affine_inverse() * at)
	var l := G.flat(_nose() - G.player.global_position).length()
	out = clampf(l, Haul.LEASH, REST) if cargo else clampf(l, LEAST, FULL)
	_last = b.global_position
	_feel = 0.0
	_near = false
	_stuck = 0.0
	G.player.acts.dirty = true


func drop() -> void:
	var b := body
	body = null
	hauling = false
	if is_instance_valid(_wrap):
		_wrap.queue_free()
	_wrap = null
	if _line:
		_line.visible = false
	if G.player.hands.phase("haul") >= 0.0:
		G.player.hands.cancel()
	if is_instance_valid(b):
		_slip_on(b, false)
		if b is LooseItem and (b as LooseItem).towed:
			(b as LooseItem).let_go()
	_was_slick = false  # груз мог пропасть вместе со скользким низом: следующему это не засчитывают
	G.player.acts.dirty = true


## Взяться за верёвку от построенного плота или шлюпки.
func fasten(v: Vehicle, at: Vector3) -> void:
	if v.moored:
		G.say(Lang.t("Сначала подними якорь"), "bad")
		return
	for c: Node in G.loose.get_children():
		if c is LooseItem and (c as LooseItem).towed:
			(c as LooseItem).let_go()
	take(v, at)
	G.snd.at("place_wood", _nose(), -10.0)


## Можно ли тянуть это судно за верёвку: своё, небольшое, не на колёсах.
static func fits(v: Vehicle) -> bool:
	return v.folk == "" and not v.lost and not v.sunk and v.stowed == null and not v.hauling and v._wheels.is_empty() and G.player.deck != v and (v.is_raft() or v._len < Vehicle.BOAT and G.player.bag.count("rope") > 0)


static func _print(b: RigidBody3D) -> Rect2:
	if b is LooseItem:
		var s := (b as LooseItem).size()
		return Rect2(-s.x * 0.5, -s.z * 0.5, s.x, s.z)
	return spread(b as Vehicle)


## Прямоугольник судна в его осях.
static func spread(v: Vehicle) -> Rect2:
	if v.is_raft():
		return Rafting._whole(v)
	var c := v.center_of_mass
	return Rect2(c.x - v._wide * 0.5, c.z - v._len * 0.5, v._wide, v._len)


## Привязать в точке at (в осях груза). На связке и плоту - петлёй вокруг ближнего бревна, на тюке и ящике - вокруг него самого.
func _bind(at: Vector3) -> void:
	var s := Shaped.Soup.new()
	var logs := []  # [место бревна, длина, толщина]
	var raft := body as Vehicle
	if raft and raft.is_raft():
		for p in raft.parts:
			if p.data.has("raft"):
				logs.append([p.xf, p.size.x, p.size.y])
	elif not cargo and body is LooseItem:
		var all: Array = (body as LooseItem).st.logs
		for i in all.size():
			var part: Dictionary = Items.get_def(all[i].id).part
			logs.append([Transform3D(Basis.IDENTITY, Vector3(0, 0, (i - (all.size() - 1) * 0.5) * 0.33)), float(all[i].get("l", part.size.x)), float(part.size.y)])
	if not logs.is_empty():
		var best := []
		var bd := 1e9
		for q: Array in logs:
			var o: Vector3 = (q[0] as Transform3D).affine_inverse() * at
			var d := Vector2(o.z, maxf(0.0, absf(o.x) - float(q[1]) * 0.5)).length()
			if d < bd:
				bd = d
				best = [q, clampf(o.x, -float(q[1]) * 0.5 + 0.20, float(q[1]) * 0.5 - 0.20)]
		var t: Transform3D = best[0][0]
		var r := float(best[0][2]) * 0.5
		var c := t * Vector3(best[1], 0, 0)
		var ax := t.basis.x.normalized()
		for k: float in [-0.022, 0.022]:
			Props.hoop(s, c + ax * k, ax, r + 0.008, 0.017, Shaped.ROPE)
		knot = c + Vector3(0, r + 0.02, 0)
	elif cargo:
		var h := (body as LooseItem).size() * 0.5
		var x := clampf(at.x, -h.x + 0.08, h.x - 0.08)
		var z := h.z if at.z >= 0.0 else -h.z
		var y := clampf(at.y, 0.0, h.y * 0.6)
		var c := PackedVector3Array()
		for q: Vector2 in [Vector2(-1, -1), Vector2(-1, 1), Vector2(1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			c.append(Vector3(x, q.x * (h.y + 0.012), q.y * (h.z + 0.012)))
		for i in 4:
			Props.bar(s, c[i], c[i + 1], 0.017, 0.017, Shaped.ROPE)
		knot = Vector3(x, y, z + signf(z) * 0.02)
	else:
		knot = at
	Props._egg(s, knot, Vector3(0.036, 0.030, 0.036), Shaped.ROPE)
	if is_instance_valid(_wrap):
		_wrap.queue_free()
	_wrap = MeshInstance3D.new()
	_wrap.mesh = Shaped.to_mesh(s)
	_wrap.material_override = G.mat("solid")
	Shade.cast(_wrap, false)
	body.add_child(_wrap)


func _nose() -> Vector3:
	return body.global_transform * knot


# --- кнопки


func offer(a: Acts) -> void:
	if not busy():
		return
	var p := G.player
	var free := Acts.act(Lang.t("Отпустить"), "@hand", "take", 0.2, drop)
	free.next = true
	if p.vehicle or p.mount or p.rest != "":
		a.list.append(free)
		return
	_near = gap() < (CLOSE + 0.35 if _near else CLOSE) or out <= LEAST + 0.01
	if _near:
		# Груз уже у ног: главной остаётся кнопка того, на что смотришь.
		a.list.insert(mini(1, a.list.size()), free)
		return
	var q := Acts.act(title(), "rope", "haul", _beat(), _stroke, true)
	q.top = true
	var bad := _bars(a)
	if bad != "":
		q.off = bad
	a.list.push_front(free)
	a.list.push_front(q)


## Почему сейчас не притянуть. Пусто - можно.
func _bars(a: Acts) -> String:
	if a._burdened():
		return Lang.t("Руки заняты")
	if not footing():
		return Lang.t("Нет опоры под ногами")
	if _sea < 0.3 and _kg() > 1200.0:
		return Lang.t("Не сдвинуть: тяжело")
	if G.player.energy < 1.5:
		return Lang.t("Нет сил, передохни")
	return ""


## Под ногами твёрдо: земля, палуба или дно, хоть по грудь. Плывя, груз не притянешь.
func footing() -> bool:
	var p := G.player
	if is_instance_valid(p.deck):
		return true
	if not p.in_water:
		return true
	if p.underwater:
		return false
	return p.is_on_floor() or not G.ray(p.global_position + Vector3(0, 0.3, 0), p.global_position - Vector3(0, 0.12, 0), G.SOLID, [p.get_rid()]).is_empty()


## Сколько от ног игрока до края груза, по плану.
func gap() -> float:
	var q := body.global_transform.affine_inverse() * G.player.global_position
	var f := Vector2(q.x, q.z)
	return f.distance_to(f.clamp(_foot.position, _foot.end))


# --- выбирают верёвку


## Каким тяжёлым груз чувствуется в руках, кг: связку считаем мокрым лесом, а не сухим весом брёвен.
func _kg() -> float:
	return body.mass * (1.0 if cargo or body is Vehicle else 3.2)


## Один перехват, секунд: тяжёлое по земле - медленнее.
func _beat() -> float:
	return lerpf(clampf(0.8 + _kg() * 0.0012, 0.85, 1.5), 0.85, _sea)


## Сколько верёвки выбирают за перехват.
func _bite() -> float:
	return lerpf(clampf(150.0 / _kg(), 0.26, 0.60), clampf(420.0 / _kg(), 0.40, 0.75), _sea)


## Середина перехвата: силы и звук.
func _stroke() -> void:
	if not busy():
		return
	G.player.acts._tire(lerpf(clampf(_kg() * 0.006, 0.6, 3.6), clampf(_kg() * 0.0012, 0.3, 0.9), _sea))
	G.snd.at("cloth", G.player.eye() + G.player.look() * 0.4, -15.0, -0.1)
	if _sea > 0.5:
		G.snd.any("splash", 3, _nose(), -14.0)
	elif _kg() > 150.0:
		G.snd.any("creak", 3, _nose(), -12.0)


## Палец убран. Начатый первым перехват доводят, дальше останавливаются сразу.
func ease() -> void:
	if _strokes > 1 and G.player.hands.phase("haul") >= 0.0:
		G.player.hands.cancel()
	_strokes = 0


## Доля хода руки в перехвате.
static func grip(t: float) -> float:
	return smoothstep(0.10, 0.90, t)


func _reel(p: Player, l: float) -> void:
	var ph := p.hands.phase("haul")
	var on := ph >= 0.0 or p.acts.held and p.acts._down == title() and _strokes > 0
	if hauling and not on:
		out = maxf(out, l)  # отпустил - груз больше не идёт
	hauling = on
	if ph < 0.0:
		return
	if _turn != p.hands.turns:
		_turn = p.hands.turns
		_strokes += 1
		_s = 0.0
	var s := grip(ph)
	var by := (s - _s) * _bite()
	_s = s
	if not footing() or gap() < CLOSE * 0.8:
		return
	# Провисшее подбирают быстро, натянутую - не дальше, чем поддаётся груз.
	out -= by * (4.0 if out > l + 0.2 else 1.0)
	out = maxf(maxf(out, LEAST), l - 0.9)


## Насколько груз держит самого игрока: 0 - идёт как шёл, 1 - верёвка кончилась и натянута.
func holds(p: Player, dir: Vector3) -> float:
	if not busy() or _sea > 0.5:
		return 0.0
	var to := (_nose() - p.global_position) * Vector3(1, 0, 1)
	if dir.dot(to) >= 0.0:
		return 0.0
	return clampf((to.length() - (out if cargo else FULL)) / 1.1, 0.0, 1.0)


## Скорость, с какой груз идёт за шагающим игроком.
func _pace() -> float:
	if cargo:
		return Haul.pace(body as LooseItem) * lerpf(1.0, 2.2, _sea)
	return lerpf(clampf(210.0 / _kg(), 0.35, 1.1), 9.0, _sea)


# --- натянутая верёвка тащит


func _physics_process(dt: float) -> void:
	if body == null:
		return
	if not busy():
		drop()
		return
	var p := G.player
	if p.dead or p.deck == body or p.vehicle == body:
		drop()
		return
	if cargo and (p.vehicle or p.mount or p.rest != "" or p.climbing or absf(p.global_position.y - body.global_position.y) > 3.0):
		drop()
		return
	_feel -= dt
	if _feel < 0.0:
		_feel = 0.2
		_sea = _floats()
	var nose := _nose()
	var way := (p.global_position - nose) * Vector3(1, 0, 1)
	var l := way.length()
	if l > (out + 2.7 if cargo else LOST):
		G.say(Lang.t("Верёвка выскользнула из рук") if cargo else Lang.t("Верёвка выскользнула: связка осталась позади"), "bad")
		drop()
		return
	_reel(p, l)
	if l < out - 0.3 and out > REST:
		out = maxf(REST, out - dt * 2.5)  # подошёл ближе - лишнее собрал
	elif not hauling and not cargo and _sea < 0.5 and out < FULL and l > out + 0.35:
		out = minf(FULL, l - 0.35)  # по земле за шагом не поспевает: верёвку понемногу отпускают
	var got := G.flat(body.global_position - _last).length() / maxf(dt, 0.001)
	_last = body.global_position
	if l <= out + 0.005:
		_slip_on(body, false)
		_stuck = 0.0
		if _sea < 0.99:
			# Верёвка провисла, а край груза лежит на песке: дальше сам не катится, хоть другой край уже приподняло водой.
			var k := exp(-dt * 6.0)
			body.linear_velocity *= Vector3(k, 1.0, k)
			body.angular_velocity.y *= k
		return
	_pull(way / maxf(l, 0.01), nose, l, got, dt)


func _pull(d: Vector3, nose: Vector3, l: float, got: float, dt: float) -> void:
	var b := body
	var p := G.player
	var v := b as Vehicle
	if b is LooseItem:
		(b as LooseItem).wake()
	elif v.held:
		v.held = false
	b.sleeping = false
	_slip_on(b, true)
	var dry := 1.0 - _sea
	var top := _pace()
	if hauling:
		top = maxf(lerpf(0.0, top, dry), _bite() / _beat() * 2.2)
	var want := minf(top, (l - out) * lerpf(6.0, 2.2, _sea))
	# С палубы тянут друг к другу: лёгкое идёт быстрее тяжёлого. Стоящее на песке само не поедет.
	var on: Vehicle = p.deck if hauling and is_instance_valid(p.deck) and p.deck._afloat and not p.deck.moored else null
	var has := (b.linear_velocity - (on.linear_velocity if on else Vector3.ZERO)).dot(d)
	var dv := (want - has) * (1.0 - exp(-dt * lerpf(9.0, 3.0, _sea)))
	if _sea > 0.5:
		dv = maxf(0.0, dv)  # по воде груз обгоняет верёвку сам
	if on:
		var mb := b.mass * lerpf(6.0, 1.0, _sea)
		var k := on.mass / (on.mass + mb)
		b.linear_velocity += d * dv * k
		on.sleeping = false
		on.linear_velocity -= d * dv * (1.0 - k)
	else:
		b.linear_velocity += d * dv
	var side := b.linear_velocity * Vector3(1, 0, 1)
	side -= d * side.dot(d)
	b.linear_velocity -= side * (1.0 - exp(-dt * 6.0)) * dry
	# Кочка под передним краем: груз приподнимается, а не упирается.
	_stuck = _stuck + dt if want > 0.2 and got < want * 0.2 and dry > 0.5 else 0.0
	if _stuck > 0.35:
		_stuck = 0.0
		b.linear_velocity.y = maxf(b.linear_velocity.y, 1.3)
	# Разворачивается за верёвкой: место привязи смотрит на того, кто тянет. Тяжёлое - медленно.
	var arm := (nose - b.global_transform * b.center_of_mass) * Vector3(1, 0, 1)
	if arm.length() > 0.25:
		var most := lerpf(clampf(110.0 / _kg(), 0.15, 0.7), clampf(260.0 / _kg(), 0.35, 1.0), _sea) * clampf(want / 0.4, 0.0, 1.0)
		var w := clampf(arm.signed_angle_to(d, Vector3.UP) * 1.5, -1.0, 1.0) * most
		b.angular_velocity.y = lerpf(b.angular_velocity.y, w, 1.0 - exp(-dt * 3.0))
	if not hauling and dry > 0.5 and got > 0.25:
		p.energy = maxf(0.0, p.energy - dt * _kg() * (0.014 if cargo else 0.005))
		if p.energy <= 0.5:
			G.say(Lang.t("Сил больше нет: передохни"), "bad")
			drop()
			return
	_gone += got * dt
	if _gone > lerpf(2.4, 0.9, dry):
		_gone = 0.0
		if dry > 0.5:
			G.snd.at("rub", b.global_position, -9.0)
			Fx.dust(b.global_position - Vector3(0, 0.12, 0), 0.35, Color("b09a78"))
		else:
			G.snd.any("splash", 3, nose, -15.0)


## Пока верёвка тянет, трение о землю считаем сами: оно уже в скорости груза.
func _slip_on(b: RigidBody3D, on: bool) -> void:
	if on == _was_slick:
		return
	_was_slick = on
	if _slick == null:
		_slick = PhysicsMaterial.new()
		_slick.friction = 0.0
	b.physics_material_override = _slick if on else null


## Доля груза, под которой вода держит: три места вдоль него.
func _floats() -> float:
	var n := 0.0
	var along := _foot.size.x > _foot.size.y
	var c := _foot.get_center()
	for k: float in [-0.35, 0.0, 0.35]:
		var q := body.global_transform * (Vector3(c.x + _foot.size.x * k, 0, c.y) if along else Vector3(c.x, 0, c.y + _foot.size.y * k))
		var l := G.world.water_level(q.x, q.z)
		if l > -900.0 and q.y < l + 0.4 and l - G.world.surface(q.x, q.z, l + 0.5) > 0.22:
			n += 1.0
	return n / 3.0


# --- как это выглядит


## Обе руки на верёвке: в них пусто или бухта, либо как раз тянут.
func in_hands() -> bool:
	if not busy() or G.player.vehicle or G.player.mount or G.player.rest != "":
		return false
	return hauling or G.player.acts.hand_id() in ["", "rope"] and G.player.bag.left.is_empty()


## Верёвка у рук в осях взгляда: начало - где она входит в заднюю руку, y - к грузу.
func frame() -> Transform3D:
	var cam := G.player.camera.global_transform
	var to := cam.affine_inverse() * (body.get_global_transform_interpolated() * knot)
	var from := HAND
	if to.z > -0.2:
		from.x = 0.34 if to.x >= 0.0 else -0.34  # груз за спиной: верёвка уходит мимо плеча
	var y := to - from
	y.z = minf(y.z, -0.35 * Vector2(y.x, y.y).length())
	y = y.normalized()
	var x := y.cross(Vector3.BACK).normalized()
	return Transform3D(Basis(x, y, x.cross(y)), from)


## Сколько витков в руке: чем больше выбрано, тем толще бухта.
func loops() -> int:
	return clampi(roundi((FULL * 0.55 - out) / 1.2) + 1, 1, 5) if not cargo else 1


func _process(_dt: float) -> void:
	if body == null or not busy():
		return
	if _line == null:
		_make_line()
	_line.visible = true
	var p := G.player
	var end := body.get_global_transform_interpolated() * knot
	var cam := p.camera.global_transform
	var pts := PackedVector3Array()
	var a: Vector3
	if in_hands():
		var f := frame()
		a = cam * f.origin
		pts.append(a)
		if (cam.affine_inverse() * end).z < -0.6:
			a = cam * (f * Vector3(0, REACH * 1.15, 0))  # между руками верёвка прямая
			pts.append(a)
	else:
		a = p.get_global_transform_interpolated().origin + Basis(Vector3.UP, p.yaw) * Vector3(-0.24, 0.86, 0.02)
		pts.append(a)
	var l := a.distance_to(end)
	# Провисает, пока не натянута.
	var slack := clampf(out - G.flat(end - p.global_position).length(), 0.0, 2.5)
	var sag := minf(sqrt(slack * maxf(l, 0.1)) * 0.45, maxf(0.05, a.y - end.y + 0.25)) if slack > 0.02 else 0.0
	var n := BITS - pts.size() + 1
	for i in range(1, n + 1):
		var u := float(i) / n
		pts.append(a.lerp(end, u) - Vector3(0, 4.0 * u * (1.0 - u) * sag, 0))
	for i in BITS:
		_line.multimesh.set_instance_transform(i, _bit(pts[i], pts[i + 1]))


static func _bit(a: Vector3, b: Vector3) -> Transform3D:
	var y := b - a
	var l := maxf(y.length(), 0.001)
	y /= l
	var x := y.cross(Vector3.UP if absf(y.y) < 0.95 else Vector3.RIGHT).normalized()
	return Transform3D(Basis(x, y * l * 1.02, x.cross(y)), (a + b) * 0.5)


func _make_line() -> void:
	_line = G.many()
	_line.top_level = true
	_line.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_line.multimesh = MultiMesh.new()
	_line.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	var s := Shaped.Soup.new()
	Props.cord(s, PackedVector3Array([Vector3(0, -0.5, 0), Vector3(0, 0.5, 0)]), 0.017, Shaped.ROPE)
	_line.multimesh.mesh = Shaped.to_mesh(s)
	_line.multimesh.instance_count = BITS
	_line.material_override = G.mat("solid")
	_line.custom_aabb = AABB(Vector3.ONE * -4000.0, Vector3.ONE * 8000.0)
	Shade.cast(_line, false)
	add_child(_line)


## Бухта в руке: n витков, висят петлями.
static func coil(n: int) -> Mesh:
	var id := "hawser_coil%d" % n
	if not G.has_mesh(id):
		var s := Shaped.Soup.new()
		for k in n:
			var p := PackedVector3Array()
			var wide := 0.052 + 0.006 * (k % 3)
			var long := 0.088 + 0.010 * ((k * 2) % 3)
			for i in 19:
				var t := i * TAU / 18.0
				p.append(Vector3(sin(t) * wide + 0.010 * (k - n * 0.5), cos(t) * long - long, (k - (n - 1) * 0.5) * 0.026 + sin(t * 2.0) * 0.006))
			Props.cord(s, p, 0.0125, Shaped.ROPE)
		G.keep_mesh(id, G.sewn(Shaped._arrays(s)))
	return G.mesh(id)
