class_name LogRaft
extends AnimatableBody3D
## Плот артели или каравана: брёвна кладут по одному, поверх - две жерди, их вяжут верёвкой. На корме рулевое весло на рогатине, у борта
## шест. Груз лежит на виду: брёвна пирамидой, камень кучей, остальное тюками. На плоту каравана стоит шалаш или костёр на глине.
## Нос смотрит в -z, начало - в середине брёвен на уровне воды.

const LOGS := 8  # брёвен в целом плоту
const LONG := 4.0
const PITCH := 0.33
const DECK := 0.17  # верх брёвен над серединой
const PACE := 1.7  # метров в секунду
const HALF := Vector2(1.45, 2.15)  # от середины до борта и до торцов, с запасом
const DRAFT := 0.34  # столько воды нужно под каждым углом: осадка и волна
const KEEP := 170.0  # столько килограммов держит каждое бревно сверх себя
const MAN := 75.0
## Во что грузят и сколько весит одна штука по-настоящему, кг.
const KG: Dictionary = {"log": 213.0, "stone": 45.0, "block": 90.0, "adobe": 20.0, "bamboo": 60.0, "clay": 20.0, "plank": 20.0, "fiber": 4.0, "food": 5.0, "meat": 6.0}
const PACK: Dictionary = {"fiber": "bale", "food": "sack", "meat": "keg", "clay": "sack", "goods": "crate"}  # что возят в таре
const EACH := 12  # штук в одном тюке

var laid := LOGS
var ties := 2  # сколько жердей уже привязано
var load := {}  # вид -> сколько
var kind := ""  # "tent", "fire", "goods" - плот каравана
var going := false  # идёт: гребут и толкаются
var title := ""
var stake := Vector3.INF  # к чему привязан на берегу
var fire: Fire = null
var _logs := G.many()
var _lash := MeshInstance3D.new()
var _sweep := MeshInstance3D.new()
var _pole := MeshInstance3D.new()
var _line: MeshInstance3D = null
var _foot: AnimatableBody3D = null  # опора в сходне
var _cargo: Array[MultiMeshInstance3D] = []
var _box := CollisionShape3D.new()
var _sig := 0
var _k := 0.0
var _seed := 0
var _room_at := 0

static var _made := {}


func _init(seed_ := 0) -> void:
	_seed = seed_
	collision_layer = G.LAYER_VEHICLE
	collision_mask = 0
	sync_to_physics = false
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_box.shape = BoxShape3D.new()
	add_child(_box)
	_logs.multimesh = MultiMesh.new()
	_logs.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	for n: GeometryInstance3D in [_logs, _lash, _sweep, _pole]:
		n.material_override = G.mat("multi:built" if n == _logs else "solid")
		Shade.cast(n, n == _logs)
		add_child(n)
	_sweep.mesh = _part("sweep")
	_sweep.position = Vector3(0.30, 0.86, 2.02)
	_pole.mesh = _part("pole")
	_pole.position = POLE


const POLE := Vector3(1.34, 1.15, 0.60)


## Места: рулевой на корме, шестовой у борта, остальные сидят по краям, спиной к грузу. [точка, что делает, поворот].
static func seat(i: int) -> Array:
	return [[Vector3(-0.08, DECK, 1.62), "helm", 0.0], [Vector3(0.98, DECK, 0.85), "pole", 0.0], [Vector3(-1.02, DECK, -0.45), "sit", PI * 0.5], [Vector3(-1.02, DECK, 0.75), "sit", PI * 0.5], [Vector3(1.02, DECK, 1.30), "sit", -PI * 0.5], [Vector3(1.02, DECK, -1.25), "sit", -PI * 0.5]][i % 6]


var _crew: MeshInstance3D = null
static var _figures := {}  # сколько людей -> сетка


## Простые фигурки на местах, пока живых не разглядеть: пустые плоты сами не плавают.
func dolls(n: int) -> void:
	if n <= 0:
		if _crew:
			_crew.visible = false
		return
	n = mini(n, 6)
	if not _figures.has(n):
		var s := Shaped.Soup.new()
		for i in n:
			var q := seat(i)
			Skiff.figure(s, (q[0] as Vector3) + Vector3(0, 0.02, 0), float(q[2]), q[1] != "sit", i)
		_figures[n] = Shaped.to_mesh(s)
	if _crew == null:
		_crew = MeshInstance3D.new()
		_crew.material_override = G.mat("solid")
		Shade.cast(_crew, false)
		add_child(_crew)
	_crew.mesh = _figures[n]
	_crew.visible = true


## Человек на своём месте плота: стоит у весла или шеста, а то сидит.
static func stand(q: Person, t: Transform3D, i: int) -> void:
	var s := seat(i)
	q.global_position = t * (s[0] as Vector3)
	q.velocity = Vector3.ZERO
	q._yaw = t.basis.get_euler().y + float(s[2])
	q.state = "sit" if s[1] == "sit" else "work"


## Сколько груза поднимет плот с людьми, кг.
static func room(men: int, logs := LOGS) -> float:
	return maxf(0.0, logs * KEEP - men * MAN)


static func weight(load_: Dictionary) -> float:
	var kg := 0.0
	for id: String in load_:
		kg += float(KG.get(id, 10.0)) * float(load_[id])
	return kg


## Сколько ещё таких штук войдёт.
static func fits(id: String, load_: Dictionary, men: int) -> int:
	return maxi(0, floori((room(men) - weight(load_)) / float(KG.get(id, 10.0)) + 0.01))


static func _part(id: String) -> ArrayMesh:
	if _made.has(id):
		return _made[id]
	var s := Shaped.Soup.new()
	match id:
		"sweep":
			# Начало в рогатине: рукоять внутрь плота, лопасть в воду.
			Props.bar(s, Vector3(0, 0.16, -1.05), Vector3(0, 0.02, -0.12), 0.030, 0.030, Shaped.SAPWOOD, 12.0)
			Props.bar(s, Vector3(0, 0.02, -0.14), Vector3(0, -0.62, 1.62), 0.040, 0.040, Shaped.SAPWOOD, 12.0)
			Props.bar(s, Vector3(0, -0.56, 1.50), Vector3(0, -1.06, 2.70), 0.028, 0.150, Shaped.SAPWOOD * 1.05, 12.0)
		"pole":
			Props.bar(s, Vector3(0, 1.05, 0), Vector3(0, -2.35, 0), 0.030, 0.030, Shaped.SAPWOOD, 18.0)
		"tow":
			# Канат длиной в метр вдоль x, провисает серединой.
			var last := Vector3.ZERO
			for i in range(1, 9):
				var p := Vector3(i / 8.0, -0.16 * sin(i * PI / 8.0), 0)
				Props.bar(s, last, p, 0.018, 0.018, Shaped.ROPE)
				last = p
		"clay":
			# Глиняная подушка в ладонь толщиной: на ней огонь брёвен не достаёт.
			Shaped.ball(s, Vector3.ZERO, Vector3(0, 0.13, 0), Vector3(0.80, 0, 0), Vector3(0, 0, 0.74), Color("a9714b"), 0.0, 14)
			for i in 9:
				var a := i * TAU / 9.0
				Shaped.ball(s, Vector3(cos(a) * 0.62, 0.12, sin(a) * 0.57), Vector3(0.13, 0, 0), Vector3(0, 0.09, 0), Vector3(0, 0, 0.11), Color("8f8a84"), 0.0, 8)
	_made[id] = Shaped.stepped(s)
	return _made[id]


## Вязка: жерди поперёк брёвен и по петле вокруг каждого, на последней жерди - рогатина для весла.
static func _bind(n: int, t: int) -> ArrayMesh:
	var key := "bind%d.%d" % [n, t]
	if _made.has(key):
		return _made[key]
	var s := Shaped.Soup.new()
	var half := n * PITCH * 0.5
	for k in t:
		var z := -1.28 if k == 0 else 1.32
		Props.bar(s, Vector3(-half - 0.10, 0.205, z), Vector3(half + 0.10, 0.205, z), 0.050, 0.050, Shaped.BARK, 19.0)
		for i in n:
			var x := (i - (n - 1) * 0.5) * PITCH
			for e: float in [-0.055, 0.055]:
				Props.bar(s, Vector3(x - 0.11, 0.13, z + e), Vector3(x + 0.11, 0.275, z + e), 0.016, 0.016, Shaped.ROPE)
				Props.bar(s, Vector3(x + 0.11, 0.13, z + e), Vector3(x - 0.11, 0.275, z + e), 0.016, 0.016, Shaped.ROPE)
	if t > 1:
		var c := _soup_crutch()
		s.v.append_array(Transform3D(Basis.IDENTITY, Vector3(0.30, 0, 2.02)) * c.v)
		s.n.append_array(c.n)
		s.c.append_array(c.c)
		s.uv.append_array(c.uv)
		s.uv2.append_array(c.uv2)
	_made[key] = Shaped.stepped(s)
	return _made[key]


## Рулевое весло на рогатине - любому плоту, на котором плывут. back - где кончаются брёвна.
static func steer(n: Node3D, back: float, up: float) -> void:
	if not _made.has("crutch"):
		_made["crutch"] = Shaped.stepped(_soup_crutch())
	for q: Array in [["crutch", Vector3(0.30, up, back - 0.1)], ["sweep", Vector3(0.30, up + 0.86, back - 0.1)]]:
		var m := MeshInstance3D.new()
		m.mesh = _part(q[0])
		m.material_override = G.mat("solid")
		m.position = q[1]
		Shade.cast(m, false)
		n.add_child(m)


static func _soup_crutch() -> Shaped.Soup:
	var s := Shaped.Soup.new()
	for e: float in [-1.0, 1.0]:
		Props.bar(s, Vector3(0.15 * e, 0.08, 0.0), Vector3(-0.07 * e, 0.98, 0), 0.042, 0.042, Shaped.BARK, 18.0)
	Props.bar(s, Vector3(-0.05, 0.66, 0.02), Vector3(0.05, 0.72, 0.02), 0.045, 0.045, Shaped.ROPE)
	return s


# --- вид


## Перерисовать, если что-то изменилось.
func fresh() -> void:
	var now := hash([laid, ties, load, kind])
	if now == _sig:
		return
	_sig = now
	var mm := _logs.multimesh
	var look := SitePile.look("log")
	mm.instance_count = 0
	mm.mesh = look[0]
	mm.instance_count = laid
	var wide := LOGS if ties < 2 else laid  # пока вяжут, видно, сколько места ещё пусто
	for i in laid:
		# Ровных брёвен не бывает: чуть длиннее, чуть тоньше, концы вразнобой.
		var h := float(absi(hash([_seed, i])) % 1000) / 1000.0
		var size := Basis.from_scale(Vector3(0.94 + 0.10 * h, 0.95 + 0.08 * fposmod(h * 7.0, 1.0), 0.98))
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, PI * 0.5) * size, Vector3((i - (wide - 1) * 0.5) * PITCH, 0, (fposmod(h * 13.0, 1.0) - 0.5) * 0.24)) * (look[1] as Transform3D))
	_lash.mesh = _bind(maxi(laid, 1), ties) if ties > 0 else null
	_sweep.visible = ties > 1
	_pole.visible = ties > 1 and laid >= LOGS
	(_box.shape as BoxShape3D).size = Vector3(maxf(1, laid) * PITCH, 0.32, LONG)
	_box.position.x = (laid - wide) * 0.5 * PITCH
	_box.disabled = laid < 2
	for n in _cargo:
		n.queue_free()
	_cargo.clear()
	var g := {}
	for q: Array in _stow():
		(g.get_or_add(q[0], []) as Array).append(q[1])
	for m: Mesh in g:
		var n := G.many()
		n.multimesh = MultiMesh.new()
		n.multimesh.transform_format = MultiMesh.TRANSFORM_3D
		n.multimesh.mesh = m
		n.multimesh.instance_count = (g[m] as Array).size()
		for i in (g[m] as Array).size():
			n.multimesh.set_instance_transform(i, g[m][i])
		n.material_override = G.mat("multi:built")
		Shade.cast(n, true)
		add_child(n)
		_cargo.append(n)


## Что лежит и стоит на плоту: [сетка, место].
func _stow() -> Array:
	var out := []
	var packs := []
	for id: String in load:
		var n := int(load[id])
		if n <= 0:
			continue
		if PACK.has(id):
			for i in clampi(ceili(float(n) / EACH), 1, 6):
				packs.append(PACK[id])
		elif id in ["log", "bamboo", "plank"]:
			# Длинное - вдоль, пирамидой, чуть вперёд: корма остаётся рулевому.
			var look := SitePile.look(id)
			var s := SitePile.size_of(id)
			var k := 0
			for i in mini(n, 10 if id != "plank" else 24):
				var row := 0
				k = i
				while k >= 4 - row and row < 3:
					k -= 4 - row
					row += 1
				out.append([look[0], Transform3D(Basis(Vector3.UP, PI * 0.5 + 0.02 * sin(i * 5.0)), Vector3((k - (3 - row) * 0.5) * s.z * 1.03, DECK + 0.05 + (row + 0.5) * s.y * 0.9, -0.95 + 0.08 * sin(i * 3.0))) * (look[1] as Transform3D)])
		else:
			var look := SitePile.look(id)
			var s := SitePile.size_of(id)
			var wide := maxi(1, int(1.2 / s.x))
			for i in mini(n, 30):
				var floor_ := i / (wide * 5)
				out.append([look[0], Transform3D(Basis(Vector3.UP, 0.5 * sin(i * 7.0)), Vector3(((i % wide) - (wide - 1) * 0.5) * s.x * 1.02, DECK + (floor_ + 0.5) * s.y * 0.92, -1.45 + (i / wide % 5) * s.z * 1.06)) * (look[1] as Transform3D)])
	match kind:
		"tent":
			# Шалаш поперёк плота, пол из лапника.
			for q: Array in Trek.frame():
				var p := Build.Piece.new()
				p.item = q[0]
				p.xf = Transform3D(Basis.from_scale(Vector3.ONE * 0.92), Vector3(0, DECK + 0.06, -0.55)) * (q[1] as Transform3D)
				p.size = q[2]
				var d: Dictionary = Items.get_def(p.item)
				p.mesh = str(d.part.mesh) + ("0" if d.part.has("vary") else "")
				out.append([G.mesh(p.mesh), G.build.visual_xf(p)])
		"fire":
			out.append([_part("clay"), Transform3D(Basis.IDENTITY, Vector3(0, DECK + 0.02, -0.35))])
			for i in 5:
				var look := SitePile.look("stick")
				out.append([look[0], Transform3D(Basis(Vector3.UP, 0.12 * sin(i * 4.0)), Vector3(0, DECK + 0.06 + (i / 3) * 0.08, 0.62 + (i % 3) * 0.09)) * (look[1] as Transform3D)])
		"goods":
			packs.append_array(["crate", "keg", "sack", "bale"])
	for i in mini(packs.size(), 9):
		var m := Beach.mesh(packs[i]) if packs[i] != "bale" else Props.mesh("bale")
		var a := m.get_aabb()
		var k := minf(1.0, 0.74 / maxf(a.size.x, a.size.z))
		var at := Vector3((i % 2 - 0.5) * 0.78, DECK, -1.35 + (i / 2 % 3) * 0.80)
		if i > 5:
			at = Vector3(0, DECK + 0.55, -1.35 + (i - 6) * 0.8)
		var turn := Basis(Vector3.UP, 0.3 * sin(i * 2.3))
		var c := a.get_center()
		out.append([m, Transform3D(turn * Basis.from_scale(Vector3.ONE * k), at - turn * Vector3(c.x, a.position.y, c.z) * k)])
	return out


# --- движение


var _bed_at := Vector3.INF
var _bed_y := -1e9
var _bed_yaw := 0.0


## Самое высокое место дна под плотом: через перекат он переползает, а не идёт сквозь него.
func _bed(p: Vector3, yaw: float, l: float) -> float:
	if _bed_at != Vector3.INF and G.flat(p).distance_to(G.flat(_bed_at)) < 0.12 and absf(angle_difference(yaw, _bed_yaw)) < 0.05:
		return _bed_y
	_bed_at = p
	_bed_yaw = yaw
	_bed_y = G.world.height(p.x, p.z)
	if l - _bed_y > 2.5:
		return _bed_y
	var b := Basis(Vector3.UP, yaw)
	for x: float in [-1.0, 0.0, 1.0]:
		for z: float in [-1.0, 0.0, 1.0]:
			var q := p + b * Vector3(x * laid * PITCH * 0.5, 0, z * LONG * 0.5)
			_bed_y = maxf(_bed_y, minf(G.world.top(q.x, q.z), l + 0.3))
	return _bed_y


## Поставить на воду или на песок у воды. p - где, yaw - куда нос.
func put(p: Vector3, yaw: float, snap := false) -> void:
	var l := G.water.level(p)
	# Дно меряют там, где плот сейчас, а не там, куда его ведут: иначе на откосе он на миг уходит в песок.
	var far := snap or global_position.distance_to(p) > 6.0
	var at := p if far else global_position.lerp(p, 0.5)
	var swims := l > -900.0
	var y := 0.0 if swims else _bed(at, yaw, G.world.top(at.x, at.z)) + 0.17  # вытащен носом на берег
	if swims:
		var up := l + 0.03 - minf(0.09, weight(load) / 16000.0)
		var low := _bed(at, yaw, l) + 0.17
		swims = low < up  # на мели не качает
		y = maxf(up if far else lerpf(global_position.y, up, 0.5), low)
	var tm := Time.get_ticks_msec() * 0.001 + float(_seed % 7)
	var rock := Basis(Vector3.BACK, sin(tm * 0.8) * 0.012) * Basis(Vector3.RIGHT, sin(tm * 0.63 + 1.0) * 0.010) if swims else Basis.IDENTITY
	global_transform = Transform3D(Basis(Vector3.UP, yaw) * rock, Vector3(at.x, y, at.z))
	var now := Time.get_ticks_msec()
	if now > _room_at:
		_room_at = now + 250
		# Кто бредёт у берега там, куда причаливают, расступается. Кто на плоту - выше брёвен, его это не касается.
		Person.clear_out(global_transform * Transform3D(Basis.IDENTITY, Vector3(0, -0.45, 0)), Vector3(laid * PITCH * 0.5, 0.45, LONG * 0.5))


## Вся ли связка на воде: промер под углами, бортами и торцами.
static func clear(p: Vector3, yaw: float) -> bool:
	var b := Basis(Vector3.UP, yaw)
	for x: float in [-HALF.x, 0.0, HALF.x]:
		for z: float in [-HALF.y, 0.0, HALF.y]:
			var q := p + b * Vector3(x, 0, z)
			if G.world.water_level(q.x, q.z) - G.world.height(q.x, q.z) < DRAFT:
				return false
	return true


## Ближнее к берегу место, где связка вся на воде. out - куда отходить от берега. Нет такого - где было.
static func off(p: Vector3, yaw: float, out: Vector3, far := 12.0) -> Vector3:
	out = (out * Vector3(1, 0, 1)).normalized()
	for i in int(far / 0.4) + 1:
		if clear(p + out * i * 0.4, yaw):
			return p + out * i * 0.4
	return p


## Хуже всех сидящий плот из тех, что на виду: для проверок.
static func worst() -> float:
	var most := -INF
	for n in G.folk.get_children() + G.loose.get_parent().get_children():
		if n is LogRaft and not n.is_queued_for_deletion():
			most = maxf(most, (n as LogRaft).aground())
	return most


## Насколько низ брёвен ниже земли, м. Меньше нуля - на плаву.
func aground() -> float:
	var most := -INF
	for x: float in [-1.0, 0.0, 1.0]:
		for z: float in [-1.0, 0.0, 1.0]:
			var q := global_transform * Vector3(x * laid * PITCH * 0.5, -0.15, z * LONG * 0.5)
			most = maxf(most, G.world.top(q.x, q.z) - q.y)
	return most


func _process(dt: float) -> void:
	_k = move_toward(_k, 1.0 if going else 0.0, dt)
	var f := Rowing.phase() * 0.62
	# Весло юлит за кормой, шест втыкают в дно и отходят назад вместе с ним.
	_sweep.rotation = Vector3(0.05 * cos(f), 0.30 * sin(f) * _k, 0)
	var u := fposmod(f / TAU, 1.0)
	var lift := smoothstep(0.62, 0.72, u) * (1.0 - smoothstep(0.92, 1.0, u))
	_pole.rotation.x = lerpf(0.0, lerpf(-0.42, 0.42, smoothstep(0.0, 0.62, u) - smoothstep(0.70, 0.98, u)), _k)
	_pole.position = POLE + Vector3(0, 0.55 * lift, 0) * _k
	if is_instance_valid(fire):
		fire.global_transform = global_transform * Transform3D(Basis.IDENTITY, Vector3(0, DECK + 0.13, -0.35))


## Костёр на глине. on - развести или погасить.
func light(on: bool) -> void:
	if on and not is_instance_valid(fire):
		fire = G.fires.make(global_transform * Vector3(0, DECK + 0.13, -0.35), "campfire")
		fire.folk = true
		fire.fuel = 900.0
		fire.rebuild()
		fire.ignite()
	elif not on and is_instance_valid(fire):
		G.fires.drop(fire)
		fire = null


## Верёвка от носа к колу на берегу.
func moor(at: Vector3) -> void:
	if stake.is_equal_approx(at) or at == Vector3.INF and _line == null:
		return
	stake = at
	if at == Vector3.INF:
		_line.queue_free()
		_line = null
		if is_instance_valid(_foot):
			_foot.queue_free()
		return
	if _line == null:
		_line = MeshInstance3D.new()
		_line.material_override = G.mat("solid")
		_line.top_level = true
		Shade.cast(_line, false)
		add_child(_line)
	var s := Shaped.Soup.new()
	var a := global_transform * Vector3(0.9, DECK + 0.08, -1.3)
	var b := at + Vector3(0, 0.42, 0)
	Props.bar(s, at - Vector3(0, 0.35, 0) - at, at + Vector3(0.05, 0.60, 0.03) - at, 0.055, 0.055, Shaped.BARK, 18.0)
	var last := a - at
	for i in range(1, 9):
		var t := i / 8.0
		var p := a.lerp(b, t) - at - Vector3(0, sin(t * PI) * a.distance_to(b) * 0.06, 0)
		Props.bar(s, last, p, 0.017, 0.017, Shaped.ROPE)
		last = p
	# Сходня: доска с плота на сухое.
	var o := global_transform.affine_inverse() * at
	var edge := global_transform * Vector3(clampf(o.x, -1.15, 1.15), DECK + 0.02, clampf(o.z, -1.85, 1.85)) - at
	var foot := edge.normalized() * 0.15 + Vector3(0, 0.05, 0)
	if edge.length() > 0.6 and edge.length() < 7.5:
		for e: float in [-0.17, 0.17]:
			var w := (edge * Vector3(1, 0, 1)).normalized().cross(Vector3.UP) * e
			Props.bar(s, foot + w, edge + w, 0.15, 0.028, Shaped.BOARD, 17.0)
		if not is_instance_valid(_foot):
			_foot = Wares.footing(self, Vector3.ONE)
			_foot.top_level = true
		var x := (edge - foot).normalized()
		var z := x.cross(Vector3.UP).normalized()
		(_foot.shape_owner_get_shape(_foot.get_shape_owners()[0], 0) as BoxShape3D).size = Vector3(edge.distance_to(foot), 0.10, 0.64)
		_foot.global_transform = Transform3D(Basis(x, z.cross(x), z), at + (foot + edge) * 0.5 - Vector3(0, 0.022, 0))
	elif is_instance_valid(_foot):
		_foot.queue_free()
	_line.mesh = Shaped.to_mesh(s)
	_line.global_transform = Transform3D(Basis.IDENTITY, at)


func _exit_tree() -> void:
	if is_queued_for_deletion():
		light(false)


## Что видно под прицелом.
func hail(a: Acts) -> void:
	a.label = title if title != "" else Lang.t("Плот")
	if ties < 2:
		a.label += "\n" + Lang.t("Вяжут: брёвен %d из %d") % [laid, LOGS]
		return
	var names: Array[String] = []
	for id: String in load:
		if int(load[id]) > 0:
			names.append("%s %d" % [Lang.low(Items.title(id)) if Items.has(id) else {"food": Lang.t("еда"), "goods": Lang.t("припасы")}.get(id, id), int(load[id])])
	a.label += "\n" + (", ".join(names) if not names.is_empty() else {"tent": Lang.t("шалаш для ночлега"), "fire": Lang.t("костёр на глине"), "goods": Lang.t("припасы")}.get(kind, Lang.t("пустой, привязан")))
