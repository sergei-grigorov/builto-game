class_name LooseItem
extends RigidBody3D
## Одна вещь на земле. Дерево плавает, камень тонет, тяжёлое на голову - больно.

const BLACK := Color(0.27, 0.23, 0.21)  # обгорело

var st: Dictionary
var _size: Vector3
var _calm := 0.0
var _density := 1.0
var _wet := false
var _probe := 0.0
var notch: Dictionary = {}
var _mi: MeshInstance3D
var _cut: Dictionary = {}
var _was := Vector3.ZERO  # скорость до удара
var _smudge: MeshInstance3D = null  # тень вплотную под лежащей вещью
var packed: Array = []  # с кем вместе её рисует Litter
var _trunk := 0.0  # радиус бревна и другого длинного кругляка, 0 - вещь не из них


func setup(s: Dictionary, size: Vector3) -> void:
	st = s
	_size = size
	collision_layer = G.LAYER_LOOSE
	collision_mask = G.SOLID | G.LAYER_LOOSE
	var d: Dictionary = Items.get_def(s.id)
	var w := maxf(0.2, Items.weight({"id": s.id, "n": 1, "l": s.l} if s.has("l") else {"id": s.id, "n": 1}))
	mass = clampf(w * (3.0 if s.has("l") else 1.0), 0.3, 220.0)
	if s.has("mass"):
		mass = clampf(float(s.mass), 5.0, 900.0)
	var stuff: String = d.part.stuff if d.has("part") else ("wood" if d.has("fuel") or d.has("food") else "stone")
	_density = float(Items.STUFF[stuff].rho) / 1000.0 if stuff != "cloth" else 0.6
	if d.c == "food" or s.id in ["bucket", "paddle", "torch"]:
		_density = 0.75
	var cs := CollisionShape3D.new()
	if d.has("part") and d.part.get("round", false):
		var c := CylinderShape3D.new()
		c.radius = size.y * 0.47
		c.height = size.x
		cs.shape = c
		cs.rotation.z = PI * 0.5
	elif Haul.rolls(s.id):
		var c := CylinderShape3D.new()
		c.radius = size.x * 0.5
		c.height = size.y
		cs.shape = c
	else:
		cs.shape = _brick(size)
	add_child(cs)
	if d.get("shape", false):
		# Шпангоут и киль лежат своей формой, а не коробкой.
		var q := Build.Piece.new()
		q.size = size
		q.data = Yard.default_data(s)
		var all := Shaped.shapes(q)
		cs.shape = all[0]
		for i in range(1, all.size()):
			var c := CollisionShape3D.new()
			c.shape = all[i]
			add_child(c)
	var mi := G.item_model(s, self)
	_mi = mi
	if s.has("soot"):
		G.dye(mi, "tint", BLACK)
	if s.has("tips"):
		Notch.dress(mi, s.id, size, [], s.tips)
	if d.get("heavy", false):
		# Валун катится и бьёт: форма по самой модели, задевает и живых.
		var k := big()
		mi.scale = Vector3.ONE * k
		mass = clampf(w * k * k * k, 2.0, 320.0)
		cs.shape = LooseItem.hull(mi.mesh, k)
		collision_mask |= G.LAYER_BODY
		if G.player:
			add_collision_exception_with(G.player)
		body_shape_entered.connect(_strike)
	G.dye(mi, "lift", clampf(0.55 - size.y, 0.0, 0.5))
	var real: bool = not str(d.m).begins_with("p_")
	if real and mi.mesh:
		var a := mi.mesh.get_aabb()
		mi.position = -(a.position + a.size * 0.5) * mi.scale
	if s.get("lit", false) and Lamps.has(s.id):
		Lamps.Drop.on(self)
	if s.has("load"):
		refresh_mass()
		Cargo.show(s, self, size.y * 0.5)
	continuous_cd = true
	linear_damp = 0.15
	angular_damp = 1.2
	contact_monitor = mass > 12.0
	max_contacts_reported = 2 if mass > 12.0 else 0
	if d.has("part") and d.part.get("round", false) and size.x > size.y * 4.0:
		_trunk = size.y * 0.47
		angular_damp = 0.5
		contact_monitor = true
		max_contacts_reported = 4
	if mass > 12.0:
		body_entered.connect(_bump)


static var _bricks: Dictionary = {}  # размер -> форма: у сотни камешков она одна


static func _brick(size: Vector3) -> BoxShape3D:
	var had: BoxShape3D = _bricks.get(size)
	if had == null:
		if _bricks.size() > 200:
			_bricks.clear()  # обрубки бывают любой длины
		had = BoxShape3D.new()
		had.size = size
		_bricks[size] = had
	return had


static var _hulls: Dictionary = {}  # сетка и размер -> готовая форма


## Выпуклая форма глыбы в k раз больше обычной. Оболочку по граням модели движок ищет долго, а глыб в обвале до девяти: ищем один раз на
## модель, дальше только растягиваем. Зовут и из рабочего потока: там её ещё и лепят для физики, см. G.ripen.
static func hull(m: Mesh, k: float) -> ConvexPolygonShape3D:
	var size := roundi(k * 100.0)
	var key := Vector2i(m.get_instance_id() & 0x7fffffff, size)
	var had: Variant = G.peek(_hulls, key)
	if had != null:
		return had
	if Laps.on and OS.get_thread_caller_id() == OS.get_main_thread_id():
		Laps.made(&"форма глыбы в кадре")  # должна была поспеть в рабочем потоке, см. Player._boulders
	var pts: Variant = G.noted(m, "hull")
	if pts == null:
		Laps.asked(&"оболочка глыбы")
		var form := m.create_convex_shape(true, true)
		pts = form.points if form else PackedVector3Array()
		if pts.size() >= 4:
			G.note(m, "hull", pts)
		else:
			# Движок оболочки не дал: глыба пока катится коробкой, а в следующий раз спросим снова.
			pts = PackedVector3Array(range(8).map(func(i: int) -> Vector3: return m.get_aabb().get_endpoint(i)))
	var box := m.get_aabb()
	var out := PackedVector3Array()
	for p: Vector3 in pts:
		out.append((p - box.position - box.size * 0.5) * size * 0.01)
	var s := ConvexPolygonShape3D.new()
	s.points = out
	return G.keep(_hulls, key, s)


func _ready() -> void:
	if st.id == "carcass" and st.has("kind"):
		_lay.call_deferred()


func _lay() -> void:
	G.fauna.lay(st, global_position)
	queue_free()


## Размеры всех глыб, на какие расколется эта: см. crack.
static func shards(k: float) -> Array[float]:
	var out: Array[float] = []
	if k > 1.3:
		for i in 2:
			var s := maxf(0.8, k * (0.62 - 0.08 * i))
			out.append(s)
			out.append_array(shards(s))
	return out


## Во сколько раз глыба больше обычного валуна.
func big() -> float:
	return float(st.get("s", 1.0))


## Валун налетел на что-то: камень колет, зверя сбивает, лёгкую стенку проламывает.
func _strike(rid: RID, b: Node, shape: int, own: int) -> void:
	var since := Laps.open()
	_knock(rid, b, shape, own)
	Laps.shut(&"удары вещей", since)


func _knock(_rid: RID, b: Node, shape: int, _own: int) -> void:
	var v := _was.length()
	if v < 3.0:
		return
	var at := global_position + _was.normalized() * _size.x * 0.4
	if b is LooseItem and Items.get_def((b as LooseItem).st.id).get("heavy", false):
		(b as LooseItem).crack(v * 0.32, at)
		crack(v * 0.10, at)
	elif b is Creature or b is Person:
		b.call("hurt", v * 7.0, global_position, G.player)
		_was *= 0.3
	elif b is CollisionObject3D and (b as CollisionObject3D).collision_layer & G.LAYER_TREE:
		var it := G.flora.by_body(b, shape)
		if not it.is_empty() and FloraDefs.LIST[it.k].t == "rock":
			G.flora.crack(it, v * 0.36, at)
			crack(v * 0.10, at)
	elif b is CollisionObject3D and (b as CollisionObject3D).collision_layer & G.LAYER_BUILD:
		G.build.hit_at(b, shape, v * 9.0)


## Удар по валуну; копится, пока не расколется на камни.
func crack(power: float, at: Vector3) -> bool:
	notch.w = float(notch.get("w", 0.0)) + power
	G.snd.any("pick", 3, at)
	Fx.burst(at, Color("a5a09c"), 9, 2.4, 0.05)
	var k := big()
	if st.has("ore"):
		if notch.w < 2.6 or is_queued_for_deletion():
			return false
		G.flora.rubble(global_position, {st.ore: Ores.worth(0.5), "stone": 1})
		queue_free()
		return true
	if notch.w < 4.0 * maxf(1.0, k * k * 0.7) or is_queued_for_deletion():
		return false
	if k > 1.3:
		# Большая глыба раскалывается на те, что уже можно унести.
		for i in 2:
			G.loose.later({"id": "boulder", "n": 1, "s": maxf(0.8, k * (0.62 - 0.08 * i))}, global_position + Vector3(0.3 - 0.6 * i, 0.1, 0) * k)
	G.flora.rubble(global_position, {"stone": 3, "flint": 1} if k > 0.7 else {"stone": 1})
	queue_free()
	return true


var _slip: Array = []  # выкатывается из стены: [откуда, на сколько, сколько ещё шагов ждать]


## Выкатиться из стены: пока бревно не вышло на свою толщину, соседние венцы его не держат.
func slip_out(thick: float) -> void:
	_slip = [global_position, thick * 1.15, 60]
	set_physics_process(true)
	collision_mask &= ~G.LAYER_BUILD
	gravity_scale = 0.1


func _slide() -> void:
	_slip[2] -= 1
	if G.flat(global_position - (_slip[0] as Vector3)).length() < float(_slip[1]) and int(_slip[2]) > 0:
		return
	_slip = []
	collision_mask |= G.LAYER_BUILD
	gravity_scale = 1.0


## Показать зарубку на лежащем бревне.
func hew(at: Vector3, saw: bool, k: float) -> void:
	# У каждой зарубки своя глубина: в этом месте бревно всё тоньше, а начатое рядом никуда не девается.
	notch.k = Notch.chop(_cut, _size, global_transform.affine_inverse() * at, k, saw)
	_hewn()


func _hewn() -> void:
	G.loose.litter.out(self)
	Notch.dress(_mi, st.id, _size, _cut.get("cuts", []), st.get("tips", [0.0, 0.0]))


## Глубина зарубки под рукой: по ней видно, сколько осталось рубить.
func hacked(at: Vector3) -> float:
	var x := (global_transform.affine_inverse() * at).x
	for c: Array in _cut.get("cuts", []):
		if absf(float(c[0]) - x) < 0.24:
			return float(c[1])
	return 0.0


## У какого острого конца стоит точка: 0 - левый, 1 - правый, -1 - торец цел или до него далеко.
func tip_at(at: Vector3) -> int:
	var x := (global_transform.affine_inverse() * at).x
	var end := 0 if x < 0.0 else 1
	return end if float((st.get("tips", [0.0, 0.0]) as Array)[end]) > 0.0 and _size.x * 0.5 - absf(x) < 0.6 else -1


## Подтесать острый конец: остриё уходит за несколько ударов, под конец торец ровный, как в срубе. Возвращает, готов ли.
func dress(end: int, k: float) -> bool:
	var tips: Array = (st.tips as Array).duplicate()
	tips[end] = maxf(0.0, float(tips[end]) - k)
	var off := minf(maxf(_size.y, _size.z) * 0.75, _size.x * 0.4) * 0.72 * minf(k, float(st.tips[end]))
	st = st.duplicate()
	st.tips = tips
	if tips[0] + tips[1] <= 0.0:
		st.erase("tips")
	_size.x -= off
	st.l = snappedf(_size.x, 0.01)
	var side := 0.5 if end == 1 else -0.5
	for c: Array in _cut.get("cuts", []):
		c[0] = float(c[0]) + off * side
	global_position -= global_basis.x * off * side
	for c: Node in get_children():
		if c is CollisionShape3D and (c as CollisionShape3D).shape is CylinderShape3D:
			((c as CollisionShape3D).shape as CylinderShape3D).height = _size.x
	_hewn()
	return tips[end] <= 0.0


func _bump(_b: Node) -> void:
	var v := linear_velocity.length()
	if v > 1.5:
		var since := Laps.open()
		G.snd.at("thud", global_position, clampf(-12.0 + v * 2.0, -12.0, 3.0))
		Laps.shut(&"стук вещей", since)


## Воды в бочке прибыло или убыло.
func look_again() -> void:
	G.loose.litter.out(self)
	if _mi and Stock.has(st.id):
		_mi.mesh = Stock.mesh(st)
	refresh_mass()
	wake()


func refresh_mass() -> void:
	mass = clampf(Cargo.weight(st), 0.3, 320.0)


func size() -> Vector3:
	return _size


## На буксире: верёвка в руке игрока, тянет её Hawser. Бочонок катят, его ведёт Haul.
var towed := false
var rolled := false  # катят перед собой, а не тянут
var last := Vector3.ZERO  # где был кадр назад
var drawn := 0.0  # ещё столько секунд тянет ворот: трава не держит
var gone := 0.0  # сколько протащили с прошлого шороха


func tow() -> void:
	for c: Node in G.loose.get_children():
		if c is LooseItem and (c as LooseItem).towed:
			(c as LooseItem).let_go()
	towed = true
	wake()
	last = global_position
	add_collision_exception_with(G.player)
	if not rolled:
		# Привязывают там, куда смотрел, когда взялся.
		var a := G.player.acts
		var at: Vector3 = a.hit.get("position", Vector3.INF) if a.target == self else Vector3.INF
		a.tug.take(self, at)


func let_go() -> void:
	towed = false
	rolled = false
	if Haul.now == self:
		Haul.now = null
	remove_collision_exception_with(G.player)
	if G.player.acts.tug.body == self:
		G.player.acts.tug.drop()


var _dip := false  # в воде ли
var _dip_t := 0.0
var _dip_at := Vector3.ZERO


func _physics_process(dt: float) -> void:
	if not Laps.on:
		_each_step(dt)
		return
	var since := Laps.open()
	_each_step(dt)
	Laps.shut(&"шаг вещей", since)


func _each_step(dt: float) -> void:
	if not _slip.is_empty():
		_slide()
	if towed and rolled:
		if not Haul.step(self, dt) and towed:
			let_go()
		last = global_position
	if freeze:
		if not _way.is_empty():
			_step_out(dt)
		elif _slip.is_empty() and not towed:
			set_physics_process(false)  # лежит: шаги ему ни к чему, пока не разбудят. Вещей в деревне сотни, а шагов в кадре два-три
		return
	_was = linear_velocity
	# Сперва поднимаем, потом смотрим, готова ли земля: сплошная порода куска сетки не имеет, и провалившееся застревало бы в ней навсегда.
	_probe -= dt
	if _probe < 0.0:
		_probe = 0.15
		_rise()
	if not G.terrain.loaded(global_position):
		# Земли здесь ещё нет: вещь ждёт на месте. С нулевой скоростью она всё равно оседала бы от веса, по ладони в секунду.
		linear_velocity = -get_gravity() * gravity_scale * dt
		angular_velocity = Vector3.ZERO
		return
	var l := G.water.level(global_position)
	if l > -900.0 and global_position.y < l + _size.y * 0.5:
		# Ниже уровня моря бывает и сухая пещера. Есть ли здесь вода, ядро ищет долго: спрашиваем, когда вещь сдвинулась на две ладони.
		_dip_t -= dt
		if _dip_t < 0.0 or _dip_at.distance_squared_to(global_position) > 0.04:
			_dip_t = 0.15
			_dip_at = global_position
			# Спрашивают под самой поверхностью: над гребнем ответ «нет» держался бы ещё полдюжины шагов, и плавучее раскачивалось само собой.
			_dip = G.water.covers(Vector3(global_position.x, minf(global_position.y, l - 0.05), global_position.z))
	else:
		_dip = false
		_dip_t = 0.0
	if _dip:
		if not _wet:
			_wet = true
			if linear_velocity.y < -2.0:
				Fx.splash(Vector3(global_position.x, l, global_position.z), clampf(mass / 60.0, 0.2, 1.5))
		var sub := clampf((l - global_position.y) / maxf(_size.y, 0.1) + 0.5, 0.0, 1.0)
		apply_central_force(Vector3.UP * mass * 9.8 * sub / _density)
		linear_velocity *= 1.0 - 2.2 * dt * sub
		angular_velocity *= 1.0 - 2.5 * dt * sub
		_calm = 0.0
		return
	_wet = false
	drawn -= dt
	if _trunk > 0.0 and not towed:
		if drawn <= 0.0:
			_sod(dt)
		_shins(dt)
	var v := linear_velocity.length()
	if mass > 9.0 and v > 4.5 and _on_player():
		G.player.crushed(sqrt(mass) * v * 0.33)
		linear_velocity *= 0.3
	if v < 0.08 or _trunk > 0.0 and _still(dt):
		_calm += dt
		if _calm > 1.5:
			if _fidgets < 6 and not towed and _uneasy():
				_fidgets += 1
				_calm = 0.0
				return
			freeze = true
			_ease(false)
			_lain = global_position if _tended else Vector3.INF
			_settle()
	else:
		_calm = 0.0


# --- держит ли лежачее хоть что-нибудь


var _fidgets := 0  # сколько раз уже не дали застыть: в воздухе или торчком
var _tended := false  # разбудил обход, а не человек
var _lain := Vector3.INF  # где его уже проверили и где оно снова легло


## Длинная вещь вдоль самой себя, м.
func along() -> Vector3:
	var b := global_basis.orthonormalized()
	return b.x * _size.x if _size.x >= maxf(_size.y, _size.z) else b.y * _size.y if _size.y >= _size.z else b.z * _size.z


func sure() -> bool:
	return _lain != Vector3.INF and _lain.distance_to(global_position) < 0.05


## Стоит ли уже под ним всё, что должно стоять: земля и постройки. Пока их нет, проверять нечего - опора ещё не встала.
func settled_ground() -> bool:
	var h := along() * 0.5
	for p: Vector3 in [global_position, global_position - h, global_position + h]:
		if not G.terrain.loaded(p) or G.build.waits(p) or G.build.waits(p - Vector3(0, 1.0, 0)) or G.terrain.digging(Flora.cell(p)):
			return false
	return true


const FEEL := 0.04  # на столько ниже щупаем опору бревна
const NEAR := 0.15  # а под мелочью щель в ладонь не видна: будить её - значит разбирать кучку, которую рисует Litter

var _aside := Vector3.ZERO  # куда его отпирает стена, к которой оно прижалось
var _smooth: PhysicsMaterial = null  # своё скольжение у стены. Чужое - верёвка тянет, см. Hawser._slip_on - не трогаем


func _ease(on: bool) -> void:
	if on and physics_material_override == null:
		_smooth = PhysicsMaterial.new()
		_smooth.friction = 0.05
		physics_material_override = _smooth
	elif not on and _smooth != null:
		if physics_material_override == _smooth:
			physics_material_override = null
		_smooth = null


## Провалилось в сплошную породу.
func buried() -> bool:
	return G.world.density(global_position) > 1.0


## Держат ли его с обеих сторон от середины. Щупаем самой его формой чуть ниже. Стена сбоку - не опора: бревно, заклиненное концом о
## фундамент, висит.
func held() -> bool:
	var cs: CollisionShape3D = null
	for c: Node in get_children():
		if c is CollisionShape3D:
			cs = c
			break
	if cs == null or cs.shape == null:
		return true
	var u := PhysicsShapeQueryParameters3D.new()
	var a := along()
	var l := a.length()
	if l < 0.6:
		# Мелочь, сдвинутая вниз, вся ушла бы под тонкую сетку земли и ничего не задела: ей хватает отвесной черты сквозь середину.
		_aside = Vector3.ZERO
		var low := absf(global_basis.x.normalized().y) * _size.x + absf(global_basis.y.normalized().y) * _size.y + absf(global_basis.z.normalized().y) * _size.z
		var r := PhysicsRayQueryParameters3D.create(global_position + Vector3(0, 0.25, 0), global_position - Vector3(0, low * 0.5 + NEAR, 0), collision_mask & ~G.LAYER_BODY, [get_rid()])
		return not get_world_3d().direct_space_state.intersect_ray(r).is_empty() or G.water.level(global_position) > global_position.y - _size.y
	# Тонкое сдвигаем на четверть толщины: палка или доска, ушедшая под сетку земли почти вся, ничего не касалась, и лежачую будили без конца.
	u.shape = cs.shape
	u.transform = cs.global_transform.orthonormalized().translated(Vector3(0, -(FEEL if _trunk > 0.0 else minf(0.07, maxf(0.015, _size[_size.min_axis_index()] * 0.25))), 0))
	u.collision_mask = collision_mask & ~G.LAYER_BODY
	u.exclude = [get_rid()]
	var all := get_world_3d().direct_space_state.collide_shape(u, 32)
	var pts := PackedVector3Array()
	_aside = Vector3.ZERO
	for i in range(0, all.size() - 1, 2):
		var push := all[i + 1] - all[i]
		if push.length() < 0.001 or absf(push.y) > push.length() * 0.5:
			pts.append(all[i])
		else:
			push.y = 0.0
			_aside += push * signf(push.dot(global_position - all[i]))
	if pts.is_empty():
		return G.water.level(global_position) > global_position.y - _size.y
	if absf(a.y) > l * 0.8:
		return true
	a /= l
	var lo := INF
	var hi := -INF
	for p in pts:
		var x := (p - global_position).dot(a)
		lo = minf(lo, x)
		hi = maxf(hi, x)
	return lo < l * 0.08 and hi > -l * 0.08


## Рано застывать: под ним пусто или палка встала торчком. Стоячую чуть толкаем - сама она на весу не держится.
func _uneasy() -> bool:
	var a := along()
	var l := a.length()
	if l > 0.5 and l > 2.4 * _size[_size.max_axis_index() - 1 if _size.max_axis_index() > 0 else 1] and absf(a.y) > l * 0.9:
		var way := Vector3(a.x, 0, a.z)
		way = way.normalized() if way.length() > 0.02 else Vector3(cos(mass * 7.0 + _fidgets), 0, sin(mass * 7.0 + _fidgets))
		angular_velocity += Vector3.UP.cross(way) * signf(a.y) * 2.2
		return true
	if not settled_ground() or held():
		return false
	# Заклинило: трение о стену пропадает, и бревно сползает на землю.
	_ease(true)
	if _aside.length() > 0.001:
		linear_velocity += _aside.normalized() * 0.4
	return true


var _way: Array = []  # [откуда, куда, доля пути]: застрявшее в стене выходит из неё на глазах, а не перескакивает


func _step_out(dt: float) -> void:
	var a: Transform3D = _way[0]
	var b: Transform3D = _way[1]
	_way[2] = minf(1.0, float(_way[2]) + dt * minf(2.0, 1.2 / maxf(a.origin.distance_to(b.origin), 0.01)))
	global_transform = a.interpolate_with(b, smoothstep(0.0, 1.0, float(_way[2])))
	if float(_way[2]) >= 1.0:
		wake()
		_tended = true


## Касается ли судна или телеги: такая опора уедет, и сегодняшняя проверка завтра ничего не стоит.
func _by_ship() -> bool:
	var u := PhysicsShapeQueryParameters3D.new()
	var b := BoxShape3D.new()
	b.size = _size + Vector3.ONE * 0.12
	u.shape = b
	u.transform = global_transform.orthonormalized()
	u.collision_mask = G.LAYER_VEHICLE
	return not get_world_3d().direct_space_state.intersect_shape(u, 1).is_empty()


## Лежит, а держит ли его что: см. Loose._tend. Застрявшее в стене выкладываем наружу.
func tend() -> void:
	if not _way.is_empty():
		return
	_tended = true
	if buried():
		wake()
		_tended = true
		return
	if _trunk > 0.0 and Loose.depth_in(_size, global_transform) > 0.14:
		var to := Loose.clear_of(st, global_transform, global_position)
		if not to.is_equal_approx(global_transform):
			_way = [global_transform, to, 0.0]
			set_physics_process(true)
			return
	if held() and not (absf(along().normalized().y) > 0.9 and _uneasy()):
		if not _by_ship():
			_lain = global_position
	else:
		wake()
		_tended = true


# --- брёвна: лежат в траве, катятся только по крутому и упираются в ноги


const SOD := 0.25  # трава, сучки и вмятина держат бревно на склоне до 14 градусов

var _at := Vector3.ZERO  # где лежало полсекунды назад
var _at_t := 0.0
var _lay_t := 0.0
var _legs: Array[Node3D] = []  # кто рядом с катящимся бревном
var _legs_t := 0.0
var _struck: Dictionary = {}  # кого уже ударило: номер -> когда


## Падает ли прямо на игрока: длинное меряем по всей длине, а не от середины.
func _on_player() -> bool:
	var p := G.player.global_position
	if _trunk <= 0.0:
		return p.distance_to(global_position) < maxf(0.9, _size.x * 0.4)
	var h := global_basis.x * _size.x * 0.5
	var q := Geometry3D.get_closest_points_between_segments(global_position - h, global_position + h, p + Vector3(0, 0.2, 0), p + Vector3(0, 1.6, 0))
	return q[0].distance_to(q[1]) < _trunk + 0.45


## Трение качения. Пока склон положе, чем держит трава, бревно встаёт, на крутом - разгоняется.
func _sod(dt: float) -> void:
	if get_contact_count() == 0:
		return
	var x := global_basis.x.normalized()
	if absf(x.y) > 0.75:
		return
	var base := Vector3.ZERO  # на палубе - вместе с судном
	for b: Node in get_colliding_bodies():
		if b is Vehicle:
			base = (b as Vehicle).linear_velocity
	var v := linear_velocity - base
	var side := v - x * v.dot(x)
	var cut := SOD * 9.8 * 0.667 * dt
	linear_velocity -= side.limit_length(cut)
	var w := angular_velocity.dot(x)
	angular_velocity -= x * clampf(w, -cut / _trunk, cut / _trunk)


## Дрожит, но никуда не едет: значит, легло.
func _still(dt: float) -> bool:
	_at_t += dt
	if _at_t > 0.5:
		_lay_t = _lay_t + _at_t if _at.distance_to(global_position) < 0.03 else 0.0
		_at_t = 0.0
		_at = global_position
	return _lay_t > 0.9


## Ноги на пути: лёгкое бревно встаёт, тяжёлое с разгона бьёт и толкает. Сквозь человека не катится, но и не запирает его: отойти можно всегда.
func _shins(dt: float) -> void:
	_legs_t -= dt
	# Прижатое к ногам ползёт еле-еле, и если его тогда не держать, просочится насквозь.
	if linear_velocity.length_squared() < (0.02 if _legs.is_empty() else 0.0004):
		return
	if _legs_t < 0.0:
		_legs_t = 0.15
		var r := _size.x * 0.5 + 1.6
		_legs = G.fauna.near(global_position, r)
		if G.player.global_position.distance_to(global_position) < r and G.player.vehicle == null and G.player.mount == null:
			_legs.append(G.player)
	if _legs.is_empty():
		return
	var x := global_basis.x.normalized()
	var a := global_position - x * _size.x * 0.5
	var b := global_position + x * _size.x * 0.5
	for q: Node3D in _legs:
		if not is_instance_valid(q):
			continue
		var p := q.global_position
		var two := Geometry3D.get_closest_points_between_segments(a, b, p + Vector3(0, 0.05, 0), p + Vector3(0, 1.5, 0))
		var n := (two[1] - two[0]) * Vector3(1, 0, 1)
		var gap := n.length()
		var room := _trunk + (float((q as Creature).d.rad) if q is Creature else 0.30)
		if gap > room or gap < room * 0.45 or absf(two[1].y - two[0].y) > _trunk + 0.1:
			continue  # далеко, выше или ниже - или человек уже перешагивает
		n /= gap
		var arm := two[0] - global_position
		var spin := angular_velocity - x * angular_velocity.dot(x)
		var speed := (linear_velocity + spin.cross(arm)).dot(n)
		var his := (q as CharacterBody3D).velocity.dot(n)
		_whack(q, n, speed - his)
		var into := speed - maxf(0.0, his) + clampf((room - gap) * 5.0, 0.0, 0.5)
		if into <= 0.0:
			continue
		if gap < room - 0.03 and speed < 0.4:
			# Прижатое склоном ползёт, хотя скорость и гасят: трение о землю сильнее толчка. Выдвигаем понемногу само бревно.
			global_position -= n * minf(room - gap - 0.03, 0.012)
		# Толчок туда, где коснулось: длинное бревно поворачивается вокруг ног. Скорости меняем сами: apply_impulse до конца шага
		# в angular_velocity не виден, и правка вращения стирала поворот - бревно, задевшее краем, проходило сквозь ноги.
		var k := 12.0 / (_size.x * _size.x)
		var turn := arm.cross(-n)
		turn -= x * turn.dot(x)
		var push := into / (1.0 + turn.length_squared() * k)
		linear_velocity -= n * push
		angular_velocity += turn * push * k - x * angular_velocity.dot(x) * 0.4


## Удар бревном по ногам: тем больнее, чем быстрее и тяжелее.
func _whack(q: Node3D, n: Vector3, v: float) -> void:
	var now := Time.get_ticks_msec()
	if v < 1.4 or mass < 6.0 or now < int(_struck.get(q.get_instance_id(), 0)):
		return
	_struck[q.get_instance_id()] = now + 1200
	var dmg := clampf(sqrt(mass) * (v - 1.2) * 0.75, 1.0, 30.0)
	G.snd.at("thud", global_position, -4.0)
	if q == G.player:
		G.player.felled(dmg, n * minf(v, 4.0), Lang.t("сбило бревном"))
	elif q is Creature or float((q as Person).hp) > dmg + 3.0:  # ушибёт, но насмерть не задавит
		q.call("hurt", dmg, global_position, null)


## Вещь не должна уходить под землю: если середина оказалась в породе, поднимаем на поверхность.
func _rise() -> void:
	var p := global_position
	var roof := G.world.top(p.x, p.z)
	if p.y > roof - 0.4:
		_open_at = p
	elif _open_at != Vector3.INF and p.y < roof - 1.5 and _pierced(p):
		# Мелочь на лету проскочила тонкую корку земли и летит по пещере под ней: место ей наверху, откуда упала.
		var was := G.world.top(_open_at.x, _open_at.z)
		_surface(Vector3(_open_at.x, was - 1.5, _open_at.z), was + 1.5)
		return
	if G.world.density(p) < 0.2:
		return
	var rock := p.y
	for up: float in [0.6, 1.2, 2.5, 5.0, 10.0, 25.0]:
		if G.world.density(p + Vector3(0, up, 0)) < 0.0:
			_surface(Vector3(p.x, rock, p.z), p.y + up)
			return
		rock = p.y + up


## Положить на землю над точкой at, что в породе; на высоте air уже воздух. Длинное и плоское, что ушло вниз торчком или ребром, кладём плашмя
## по склону: поднятое на полтолщины, оно нижней половиной оставалось под тонкой сеткой земли, тут же проваливалось снова и прыгало так без конца.
func _surface(at: Vector3, air: float) -> void:
	# World.surface берёт ближний узел сетки: от точки чуть выше травы узел уже в породе, и вещь клали в землю.
	for i in 10:
		var mid := (at.y + air) * 0.5
		if G.world.density(Vector3(at.x, mid, at.z)) > 0.0:
			at.y = mid
		else:
			air = mid
	var n := G.terrain.normal(at)
	var thin := _size.min_axis_index()
	if _size[thin] < _size[_size.max_axis_index()] * 0.5:
		var a := global_basis[thin].normalized()
		if a.dot(n) < 0.0:
			a = -a
		global_basis = Basis(Quaternion(a, n)) * global_basis
	var half := 0.0
	for i in 3:
		half += absf(global_basis[i].normalized().dot(n)) * _size[i] * 0.5
	global_position = at + Vector3(0, half + 0.06, 0)
	linear_velocity = Vector3.ZERO
	angular_velocity *= 0.2
	reset_physics_interpolation()


var _open_at := Vector3.INF  # где её в последний раз видели под открытым небом


## Лежит ли порода между тем местом и этим. Упала в открытый провал или в шахту - породы на пути нет.
func _pierced(p: Vector3) -> bool:
	var n := clampi(ceili(_open_at.distance_to(p) / 0.4), 2, 80)
	for i in range(1, n):
		if G.world.density(_open_at.lerp(p, float(i) / n)) > 0.2:
			return true
	return false


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSFORM_CHANGED and not packed.is_empty():
		G.loose.litter.moved(self)


func _exit_tree() -> void:
	if not packed.is_empty() and G.loose and is_instance_valid(G.loose):
		G.loose.litter.out(self)
	if not has_meta("far") and G.game and G.loose and is_instance_valid(G.loose) and mass > 1.0:
		G.loose.stir.call_deferred(global_position if is_inside_tree() else position, _size.length() * 0.5)


## Легла - под ней появляется мягкое тёмное пятно по её размеру.
func _settle() -> void:
	if _smudge != null or _size.y > 0.9 or _mi == null or _mi.mesh == null or _size.x > 2.2:
		return
	var box := _mi.mesh.get_aabb()
	var t := _mi.global_transform
	var x := (global_basis.x * Vector3(1, 0, 1))
	x = (x if x.length() > 0.4 else global_basis.z * Vector3(1, 0, 1)).normalized()
	var z := x.cross(Vector3.UP)
	var lo := Vector3.INF
	var hi := -Vector3.INF
	for i in 8:
		var p := t * box.get_endpoint(i)
		var q := Vector3(p.dot(x), p.y, p.dot(z))
		lo = lo.min(q)
		hi = hi.max(q)
	var c := (lo + hi) * 0.5
	var at := x * c.x + z * c.z + Vector3(0, lo.y, 0)
	var up := Vector3.UP
	if absf(G.world.surface(at.x, at.z, at.y + 0.5) - at.y) < 0.2:
		up = G.terrain.normal(at)
	_smudge = MeshInstance3D.new()
	_smudge.mesh = _spot()
	_smudge.material_override = G.mat("smudge")
	_smudge.top_level = true
	_smudge.visibility_range_end = 17.0
	Shade.cast(_smudge, false)
	add_child(_smudge)
	x = (x - up * x.dot(up)).normalized()
	_smudge.global_transform = Transform3D(Basis(x * ((hi.x - lo.x) * 1.12 + 0.10), up, x.cross(up) * ((hi.z - lo.z) * 1.12 + 0.10)), at + up * clampf((hi.y - lo.y) * 0.25, 0.004, 0.025))
	_smudge.reset_physics_interpolation()


static var _flat: PlaneMesh = null


static func _spot() -> PlaneMesh:
	if _flat == null:
		_flat = PlaneMesh.new()
		_flat.size = Vector2.ONE
	return _flat


func wake() -> void:
	G.loose.litter.out(self)
	if _smudge != null:
		_smudge.queue_free()
		_smudge = null
	freeze = false
	sleeping = false
	set_physics_process(true)
	_calm = 0.0
	_lay_t = 0.0
	_fidgets = 0
	_ease(false)
	_way = []
	_tended = false
	_lain = Vector3.INF


## Разрубить или распилить длинную вещь в точке: выходит две короче.
func split(at: Vector3) -> void:
	var x := clampf((global_transform.affine_inverse() * at).x, -_size.x * 0.5 + 0.3, _size.x * 0.5 - 0.3)
	var a := _size.x * 0.5 + x
	var b := _size.x - a
	var tips: Array = st.get("tips", [0.0, 0.0])
	var sharp := 1.0
	for c: Array in _cut.get("cuts", []):
		if absf(float(c[0]) - x) < 0.3 and c[4] > 0.5:
			sharp = 0.0
	for q: Array in [[a, -_size.x * 0.5 + a * 0.5, -1.0], [b, _size.x * 0.5 - b * 0.5, 1.0]]:
		var s := st.duplicate()
		s.tips = [tips[0], sharp] if q[2] < 0.0 else [sharp, tips[1]]
		s.l = snappedf(q[0], 0.05)
		G.loose.spawn(s, global_transform * Transform3D(Basis.IDENTITY, Vector3(q[1], 0.03, 0)), global_basis.x * float(q[2]) * 0.5 + Vector3(0, 0.6, 0))
	queue_free()
