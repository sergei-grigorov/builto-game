class_name LooseItem
extends RigidBody3D
## Одна вещь на земле. Дерево плавает, камень тонет, тяжёлое на голову - больно.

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
		var b := BoxShape3D.new()
		b.size = size
		cs.shape = b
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
	if s.has("tips"):
		mi.mesh = Notch.make(s.id, size, [], s.tips)
		mi.scale = Vector3.ONE
	if d.get("heavy", false):
		# Валун катится и бьёт: форма по самой модели, задевает и живых.
		var c := mi.mesh.get_aabb()
		var hull := mi.mesh.create_convex_shape(true, true)
		var pts := hull.points
		var k := big()
		mi.scale = Vector3.ONE * k
		mass = clampf(w * k * k * k, 2.0, 320.0)
		for i in pts.size():
			pts[i] = (pts[i] - c.position - c.size * 0.5) * k
		hull.points = pts
		cs.shape = hull
		collision_mask |= G.LAYER_BODY
		if G.player:
			add_collision_exception_with(G.player)
		body_shape_entered.connect(_strike)
	mi.set_instance_shader_parameter("lift", clampf(0.55 - size.y, 0.0, 0.5))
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
	if mass > 12.0:
		body_entered.connect(_bump)


## Во сколько раз глыба больше обычного валуна.
func _ready() -> void:
	if st.id == "carcass" and st.has("kind"):
		_lay.call_deferred()


func _lay() -> void:
	G.fauna.lay(st, global_position)
	queue_free()


func big() -> float:
	return float(st.get("s", 1.0))


## Валун налетел на что-то: камень колет, зверя сбивает, лёгкую стенку проламывает.
func _strike(_rid: RID, b: Node, shape: int, _own: int) -> void:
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
			G.loose.drop({"id": "boulder", "n": 1, "s": maxf(0.8, k * (0.62 - 0.08 * i))}, global_position + Vector3(0.3 - 0.6 * i, 0.1, 0) * k)
	G.flora.rubble(global_position, {"stone": 3, "flint": 1} if k > 0.7 else {"stone": 1})
	queue_free()
	return true


## Показать зарубку на лежащем бревне.
func hew(at: Vector3, saw: bool, k: float) -> void:
	# У каждой зарубки своя глубина: в этом месте бревно всё тоньше, а начатое рядом никуда не девается.
	notch.k = Notch.chop(_cut, _size, global_transform.affine_inverse() * at, k, saw)
	_hewn()


func _hewn() -> void:
	_mi.mesh = Notch.make(st.id, _size, _cut.get("cuts", []), st.get("tips", [0.0, 0.0]))
	_mi.scale = Vector3.ONE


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
		G.snd.at("thud", global_position, clampf(-12.0 + v * 2.0, -12.0, 3.0))


## Воды в бочке прибыло или убыло.
func look_again() -> void:
	if _mi and Stock.has(st.id):
		_mi.mesh = Stock.mesh(st)
	refresh_mass()
	wake()


func refresh_mass() -> void:
	mass = clampf(Cargo.weight(st), 0.3, 320.0)


func size() -> Vector3:
	return _size


## На буксире: верёвка в руке игрока. Идёт он, плывёт или правит лодкой - связка тянется следом.
var towed := false
var rolled := false  # катят перед собой, а не тянут
var last := Vector3.ZERO  # где был кадр назад
var gone := 0.0  # сколько протащили с прошлого шороха
var _line: MeshInstance3D


func tow() -> void:
	for c: Node in G.loose.get_children():
		if c is LooseItem and (c as LooseItem).towed:
			(c as LooseItem).let_go()
	towed = true
	wake()
	last = global_position
	add_collision_exception_with(G.player)
	if rolled:
		return
	_line = MeshInstance3D.new()
	_line.mesh = G.mesh("p_peeled1")
	_line.material_override = G.mat("solid")
	_line.top_level = true
	Shade.cast(_line, false)
	add_child(_line)


func let_go() -> void:
	towed = false
	rolled = false
	if Haul.now == self:
		Haul.now = null
	remove_collision_exception_with(G.player)
	if is_instance_valid(_line):
		_line.queue_free()
	_line = null


## Верёвка от груза до руки.
func line(a: Vector3, b: Vector3) -> void:
	var l := a.distance_to(b)
	if is_instance_valid(_line) and l > 0.2:
		var x := (b - a) / l
		var z := x.cross(Vector3.UP).normalized()
		_line.global_transform = Transform3D(Basis(x * l, z.cross(x) * 0.035, z * 0.035), (a + b) * 0.5)


func _drag(dt: float) -> void:
	if st.id != "lograft":
		if not Haul.step(self, dt) and towed:
			let_go()
		last = global_position
		return
	var p := G.player.global_position + Vector3(0, 0.9, 0)
	var nose := global_transform * Vector3(_size.x * 0.5 * signf((p - global_position).dot(global_basis.x) + 0.001), 0.1, 0)
	var to := p - nose
	var l := to.length()
	if l > 16.0:
		G.say(Lang.t("Верёвка выскользнула: связка осталась позади"), "bad")
		let_go()
		return
	line(nose, p)
	if l < 2.6:
		return
	wake()
	# По воде идёт легко, по земле - еле-еле: только вытащить на берег.
	var d := (to * Vector3(1, 0, 1)).normalized()
	var top := minf(9.0, 1.2 + (l - 2.6) * 2.2) if _wet else clampf(14.0 / float((st.logs as Array).size()) * 0.12, 0.35, 1.1)
	linear_velocity = Vector3(lerpf(linear_velocity.x, d.x * top, dt * 3.0), linear_velocity.y, lerpf(linear_velocity.z, d.z * top, dt * 3.0))
	var f := global_basis.x * Vector3(1, 0, 1) * signf(global_basis.x.dot(d) + 0.001)
	angular_velocity.y = lerpf(angular_velocity.y, f.signed_angle_to(d, Vector3.UP) * 1.8, dt * 4.0)


func _physics_process(dt: float) -> void:
	if towed:
		_drag(dt)
	if freeze:
		return
	_was = linear_velocity
	if not G.terrain.loaded(global_position):
		linear_velocity = Vector3.ZERO
		return
	_probe -= dt
	if _probe < 0.0:
		_probe = 0.15
		_rise()
	var l := G.water.level(global_position)
	if l > -900.0 and global_position.y < l + _size.y * 0.5 and G.water.covers(global_position):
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
	var v := linear_velocity.length()
	if mass > 9.0 and v > 4.5 and G.player.global_position.distance_to(global_position) < maxf(0.9, _size.x * 0.4):
		G.player.crushed(sqrt(mass) * v * 0.33)
		linear_velocity *= 0.3
	if v < 0.08:
		_calm += dt
		if _calm > 1.5:
			freeze = true
			_settle()
	else:
		_calm = 0.0


## Вещь не должна уходить под землю: если середина оказалась в породе, поднимаем на поверхность.
func _rise() -> void:
	var p := global_position
	if G.world.density(p) < 0.2:
		return
	for up: float in [0.6, 1.2, 2.5, 5.0, 10.0, 25.0]:
		if G.world.density(p + Vector3(0, up, 0)) < 0.0:
			global_position.y = G.world.surface(p.x, p.z, p.y + up) + minf(_size.y, 0.6) * 0.5 + 0.06
			linear_velocity = Vector3.ZERO
			angular_velocity *= 0.2
			reset_physics_interpolation()
			return


func _exit_tree() -> void:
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
	if _smudge != null:
		_smudge.queue_free()
		_smudge = null
	freeze = false
	sleeping = false
	_calm = 0.0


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
