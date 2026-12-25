class_name Poling
extends Node3D
## Шестом от дна: стоя на плоту или в шлюпке на мелком, упираются палкой, жердью, доской или веслом и толкаются туда, куда ведёт
## джойстик или смотришь. Толчок - сила на полсекунды, гаснет он так же, как от весла.

const DEEP := 2.5  # глубже палка до дна не достаёт
const WITH: Array[String] = ["stick", "bamboo", "plank", "plank_dark", "paddle"]
const TOP := 1.18  # руки над палубой
const OVER := 0.17  # сколько шеста торчит над верхней рукой
const REST := Vector3(0.24, -0.20, -0.62)  # верхняя рука, в осях взгляда
const PLANT := 0.34  # доля взмаха, когда конец встаёт на дно
const DONE := 0.84  # и когда его поднимают

var pushes := 0
var _dir := Vector3.FORWARD
var _foot := Vector3.INF  # где упёрся
var _turn := -1
var _pole: Node3D
var _shape := Vector2.ONE  # длина шеста и во сколько раз его можно вытянуть
var _id := ""
var _thin := 1.0  # вблизи толщину убавляем, чтобы шест не загораживал пол-экрана
var _box: Rect2
var _box_of: Vehicle = null
var _box_rev := -1


static func title() -> String:
	return Lang.t("Оттолкнуться")


## Держат кнопку или шест ещё в деле: шагать в это время некуда, джойстик ведёт плот.
func on() -> bool:
	var p := G.player
	return p.hands.phase("pole") >= 0.0 or p.acts.held and p.acts._down == title()


## Куда толкают: джойстик, а без него - взгляд.
func _way() -> Vector3:
	var p := G.player
	var f := Vector3(-sin(p.yaw), 0, -cos(p.yaw))
	if p.stick.length() < 0.25:
		return f
	return (f * -p.stick.y + Vector3(cos(p.yaw), 0, -sin(p.yaw)) * p.stick.x).normalized()


func offer(a: Acts) -> void:
	var p := G.player
	var v := p.deck
	if not a.hand_id() in WITH or p.vehicle or p.mount or p.rest != "" or a.angler.busy() or p.acts.tug.hauling:
		return
	if not is_instance_valid(v) or v.lost or v.sunk or v.moored or v.held or v.hauling or v._len > Vehicle.BOAT or not v.is_raft() and v._keeled and v._len > Dinghy.SHORT:
		return
	var at := _spot(v, _way())
	if at.is_empty():
		return
	var q := Acts.act(title(), a.hand_id(), "pole", 1.25, _push, true)
	if float(at.deep) > DEEP:
		# Дна нет: веслом гребут, а с палкой у воды кнопка гаснет. Строить и складывать на плоту она не мешает.
		if a.hand_kind() == "paddle":
			if not a.list.any(func(o: Dictionary) -> bool: return o.n == Lang.t("Грести")):
				a.list.push_front(Acts.act(Lang.t("Грести"), a.hand_id(), "paddle", 0.9, func() -> void: v.paddle(p.look()), true))
			return
		if a.target == v:
			return
		q.off = Lang.t("Дна не достать")
	q.top = true
	a.list.push_front(q)
	if not q.has("off") and not G.hud.tips._done.has("pole"):
		G.hud.tips.did("pole")
		G.say(Lang.t("Палкой можно оттолкнуться от дна"))


## Где шест встанет на дно: {foot - место на дне, deep - глубина там}. Пусто - воды рядом нет.
## Упираются наискосок впереди сбоку: там шест видно и плот на него не наедет. Далеко до борта - берут другую сторону.
func _spot(v: Vehicle, dir: Vector3) -> Dictionary:
	var p := G.player
	if _box_of != v or _box_rev != v.rev:
		_box_of = v
		_box_rev = v.rev
		_box = Hawser.spread(v)
	var o := p.global_position
	var inv := v.global_transform.affine_inverse()
	var q := inv * o
	var look := Vector3(-sin(p.yaw), 0, -cos(p.yaw))
	var side := Vector3.ZERO
	var far := 0.0
	var bs := 1e9
	for a: float in [-0.65, 0.65, -1.15, 1.15, -1.75, 1.75, -2.4, 2.4]:
		var w := look.rotated(Vector3.UP, a)
		var e := inv.basis * w
		var s := 9.0
		if absf(e.x) > 0.02:
			s = minf(s, ((_box.end.x if e.x > 0.0 else _box.position.x) - q.x) / e.x)
		if absf(e.z) > 0.02:
			s = minf(s, ((_box.end.y if e.z > 0.0 else _box.position.y) - q.z) / e.z)
		s = maxf(s, 0.0)
		var k := s * 0.9 + absf(a) * 0.5 + (0.1 if a > 0.0 else 0.0) + (1.2 if w.dot(dir) > 0.85 else 0.0)
		if k < bs:
			bs = k
			side = w
			far = s + 0.16
	var c := o + side * (far + 0.4)
	var l := G.world.water_level(c.x, c.z)
	if l < -900.0:
		l = G.world.water_level(v.global_position.x, v.global_position.z)
		if l < -900.0:
			return {}
	var g := G.world.surface(c.x, c.z, l + 1.0)
	# Шест идёт от рук через борт ко дну одной прямой.
	var foot := o + side * far * clampf((o.y + TOP - g) / (TOP - 0.06), 1.0, 3.4)
	foot.y = G.world.surface(foot.x, foot.z, l + 1.0)
	return {"foot": foot, "deep": l - minf(g, foot.y)}


## Середина взмаха: навалился.
func _push() -> void:
	var p := G.player
	var v := p.deck
	if not is_instance_valid(v) or _foot == Vector3.INF:
		return
	var way := _way()
	v.punt(way)
	p.acts._tire(1.5)
	pushes += 1
	G.snd.any("creak", 3, p.global_position, -13.0)


func _process(_dt: float) -> void:
	var p := G.player
	var ph := p.hands.phase("pole")
	if ph < 0.0 or not is_instance_valid(p.deck):
		if _pole:
			_pole.visible = false
		return
	if _turn != p.hands.turns:
		_turn = p.hands.turns
		_plan(p.deck)
	if _foot == Vector3.INF:
		return
	if _pole == null or _id != p.acts.hand_id():
		_make(p)
		if _pole == null:
			return
	_pole.visible = true
	# Конец шеста: заносят вперёд, ставят на дно, после толчка поднимают.
	var up := (1.0 - smoothstep(0.0, PLANT, ph)) + smoothstep(DONE, 1.0, ph)
	var tip := _foot + (Vector3(0, 0.9, 0) - _dir * 0.35) * up
	var g := grip()
	var y := (g - tip).normalized()
	var l := maxf(g.distance_to(tip) + OVER, _shape.x)
	var top := g + y * OVER
	l = minf(l, _shape.x * _shape.y)
	var x := y.cross(p.camera.global_basis.z).normalized()
	_pole.global_transform = Transform3D(Basis(x * _thin, y * (l / _shape.x), x.cross(y) * _thin), top - y * l * 0.5)


func _plan(v: Vehicle) -> void:
	_dir = _way()
	var at := _spot(v, _dir)
	if at.is_empty() or float(at.deep) > DEEP + 0.3:
		_foot = Vector3.INF
		return
	_foot = at.foot
	var p := G.player
	get_tree().create_timer(p.hands._dur * PLANT).timeout.connect(func() -> void:
		if p.hands.phase("pole") >= 0.0 and _foot != Vector3.INF:
			G.snd.any("splash", 3, _foot, -11.0)
			G.snd.at("thud", _foot, -16.0))


## Где руки держат шест, в мире. Вынес вперёд, упёрся, продавил вниз к поясу, перехватил.
func grip() -> Vector3:
	var p := G.player
	var ph := maxf(0.0, p.hands.phase("pole"))
	var a := REST
	var b := Vector3(0.22, -0.11, -0.74)
	var c := Vector3(0.21, -0.27, -0.50)
	var q := a.lerp(b, smoothstep(0.0, PLANT, ph)).lerp(c, smoothstep(0.42, 0.78, ph)).lerp(a, smoothstep(DONE, 1.0, ph))
	return p.camera.global_transform * q


## Шест для рук: начало - верхняя рука, y - вверх вдоль него. Всё в осях взгляда.
func frame() -> Transform3D:
	if _pole == null or not _pole.visible:
		return Transform3D(Basis.IDENTITY, REST)
	var inv := G.player.camera.global_transform.affine_inverse()
	var y := (inv.basis * _pole.global_basis.y).normalized()
	var x := y.cross(Vector3.BACK).normalized()
	return Transform3D(Basis(x, y, x.cross(y)), inv * grip())


## Шест во весь рост: длинная сторона вещи становится осью y.
func _make(p: Player) -> void:
	if _pole:
		_pole.queue_free()
	_pole = null
	_id = p.acts.hand_id()
	_thin = 1.0 if _id == "paddle" else 0.62
	var st := p.bag.hand()
	if st.is_empty():
		return
	_pole = Node3D.new()
	_pole.top_level = true
	_pole.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_pole)
	var m := G.item_model({"id": _id, "n": 1}, _pole, false)
	var box := m.mesh.get_aabb()
	var s := box.size * m.scale
	var c := (box.position + box.size * 0.5) * m.scale
	if s.x >= s.y and s.x >= s.z:
		m.rotation.z = PI * 0.5
		_shape = Vector2(s.x, 2.3)
	elif s.z > s.y:
		m.rotation.x = PI * 0.5
		_shape = Vector2(s.z, 2.3)
	else:
		_shape = Vector2(s.y, 1.35 if _id == "paddle" else 2.3)
	m.position = -(Basis.from_euler(m.rotation) * c)
