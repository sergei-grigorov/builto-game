class_name Fixture
extends Node3D
## Светильники в постройке и на судне: горят, светят, а подвешенные ещё и качаются. Стоящие рисует общая сетка участка,
## висящие, прибитые и те, что в кольце, - сам этот узел вместе с верёвкой или крюком. Виды светильников - в Lamps.

const SEE := 40.0  # дальше этого огонь землю не освещает, а висящее не качается
const GLASS := 60.0  # дальше этого светится одно пятно
const FAR := 170.0
const INSIDE := 18.0  # каютное и трюмное: снаружи его не видно

var piece: Build.Piece
var _light: Glow
var _fire: Array[Node3D] = []  # язычки и светящееся стекло
var _halo: MeshInstance3D = null
var _tick := 0.0
var _how := ""
var _pivot: Node3D = null  # ноль - где подвешено; висящее поворачивается вокруг него
var _body: Node3D = null  # ноль - низ модели
var _cord: MultiMeshInstance3D = null
var _near := false
var _sway := Vector2.ZERO  # отклонение от отвеса, радианы вдоль x и z мира
var _speed := Vector2.ZERO
var _was := Vector3.INF
var _vel := Vector3.ZERO
var _open := false  # на ветру
var _check := 1.0
var _miss := 0


static func make(p: Build.Piece) -> Fixture:
	var f := Fixture.new()
	f.piece = p
	f.transform = p.xf
	if p.fix == "lashed":
		Cargo.lashed_view(p, f)
	elif p.fix == "sling":
		Berth.view(p, f)
	elif p.fix == "lamp":
		f._how = p.data.get("how", "")
		f._build()
	return f


static func lamp_def(p: Build.Piece) -> Dictionary:
	return Items.get_def(p.item).get("light", {})


func _build() -> void:
	_tick = randf() * 0.3
	_check = 1.0 + randf()
	_pivot = Node3D.new()
	add_child(_pivot)
	_body = Node3D.new()
	_pivot.add_child(_body)
	if _how == "in":
		_body.scale = Vector3.ONE * float(piece.data.get("big", 1.0))
	elif _how != "":
		var m := G.model(Items.get_def(piece.item).part.mesh, _body)
		m.visibility_range_end = INSIDE if piece.data.get("inner", false) else 130.0 if piece.size.y > 0.5 else 70.0
		var f := Lamps.mount(piece.item, _how)
		if not f.is_empty():
			var n := G.model(f[0], self, _how == "arm")
			n.position = f[1]
			n.visibility_range_end = INSIDE if piece.data.get("inner", false) else 45.0
		if piece.item == "lamp_cabin" and _how == "hang":
			var y := G.model("lamp_cabin_yoke", _body)
			y.visibility_range_end = 45.0
	rig_up()


## Расставить подвес по его длине.
func rig_up() -> void:
	var h := Lamps.low(piece.item)
	var k: Dictionary = Lamps.KIND.get(piece.item, {})
	var y := -h
	match _how:
		"hang":
			y = float(k.ring) - h + float(piece.data.get("len", 0.0))
		"hook", "twig":
			y = float(k.ring) - h
		"gimbal", "foot":
			y = float(k.axis) - h
	_pivot.position = Vector3(0, y, 0)
	_body.position = Vector3(0, -h - y, 0)
	if _how == "in":  # вделан в резьбу судна: своё здесь только пламя
		_pivot.position = Vector3.ZERO
		_body.position = -_heart() * float(piece.data.get("big", 1.0))
	if _how != "hang":
		return
	var len := float(piece.data.get("len", 0.0))
	var chain: bool = piece.data.get("rope", "chain" if k.get("chain", false) else "rope") == "chain"
	if _cord:
		_cord.queue_free()
	_cord = G.many()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = G.mesh("lamp_chain" if chain else "lamp_rope")
	var n := maxi(1, roundi(len / 0.5))
	mm.instance_count = n
	for i in n:
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(1.0, len / n / 0.5, 1.0)), Vector3(0, -len * i / n, 0)))
	_cord.multimesh = mm
	_cord.material_override = G.mat("multi")
	_cord.visibility_range_end = 45.0
	Shade.cast(_cord, false)
	_pivot.add_child(_cord)


## Где сам светильник сейчас, с учётом качки.
func body_xf() -> Transform3D:
	return _body.global_transform.orthonormalized() * Transform3D(Basis.IDENTITY, Vector3(0, Lamps.low(piece.item), 0)) if _body else global_transform


## Толкнули.
func push(v: Vector3) -> void:
	_speed += Vector2(v.x, v.z)


func burning() -> bool:
	return piece.data.get("on", true) and float(piece.data.get("left", 1.0)) > 0.0


## Привязанный груз и гамак сами не живут: спрашивать их каждый кадр незачем.
func _ready() -> void:
	set_process(_pivot != null)


func _process(dt: float) -> void:
	if _pivot == null:
		return
	if _near and _how != "":
		_follow()
		_swing(dt)
	_tick -= dt
	if _tick > 0.0:
		return
	_tick = 0.3 + randf() * 0.1
	if piece.v and burning() and G.world.water_level(global_position.x, global_position.z) > global_position.y + 0.1 and (piece.v as Vehicle).sunk:
		piece.data.on = false  # судно на дне: фонари залило
	if piece.data.get("watch", false):
		# За этим огнём смотрят: с сумерек до рассвета горит и сам не кончается.
		var who := Lamps.keeper(piece.v)
		if who > 0:
			var dark: bool = G.sky.night > 0.12
			var by_hand: bool = piece.v == null and not piece.data.has("lot")
			var leapt: bool = _night < 0.0 or G.sky.night - _night > 0.3  # вечера здесь никто не видел: только показался или часы перевели
			_night = G.sky.night
			if by_hand and (dark or G.sky.dusk()):
				# Фонарь у колодца, на вышке, на пристани зажигает человек: подходит к нему, а не щёлкает издали. Выходят за час до темноты.
				_ask -= 0.35
				if dark and leapt:
					piece.data.on = true
				elif not piece.data.get("on", true) and _ask < 0.0:
					_ask = 1.5
					var data: Dictionary = piece.data  # огонёк пропадёт, когда дом сменят на дальний, а лампа останется: зажигают её
					piece.data.on = G.folk.may_light(global_position, func() -> void: data.on = true)
			else:
				piece.data.on = dark
		if who > 1:
			piece.data.left = 1.0
	var on := burning()
	if on:
		piece.data.left = float(piece.data.get("left", 1.0)) - 0.35 / float(Items.get_def(piece.item).get("burn", 3000.0))
		if piece.data.left <= 0.0:
			G.snd.at("hiss", global_position, -16.0)
	var far := G.player.global_position.distance_to(global_position)
	_near = far < SEE
	_shine(on, far)
	if far < 25.0 and G.player.active and (_how != "" or piece.data.has("hold")) and not piece.data.get("firm", false):
		_check -= 0.35
		if _check < 0.0:
			_check = 0.7
			_miss = 0 if _held() else _miss + 1
			if _miss > 2:
				Lamps.fall(piece)
				return
			_open = _how != "" and G.ray(global_position + Vector3(0, 0.5, 0), global_position + Vector3(0, 9, 0), G.LAYER_BUILD | G.LAYER_TERRAIN | G.LAYER_VEHICLE).is_empty()


var _night := -1.0  # насколько темно было в прошлый раз
var _ask := 0.0  # когда снова спросить, есть ли кому зажечь


func _shine(on: bool, far: float) -> void:
	var inner: bool = piece.data.get("inner", piece.data.get("cabin", false))
	var glass := on and far < (INSIDE if inner else GLASS)
	if glass and _fire.is_empty():
		_fire = Lamps.flames(piece.item, _body)
	for n in _fire:
		n.visible = glass
	if on and far < SEE and not piece.data.get("dim", false):
		var d := lamp_def(piece)
		if _light == null:
			_light = Glow.make(_body, d.c, d.r, 1.0, _heart())
		_light.power = float(d.e) * lerpf(0.35, 1.0, G.sky.night) * randf_range(0.94, 1.04)
	elif _light:
		_light.queue_free()
		_light = null
	# Свечу издали не разглядеть: пятно видно тем дальше, чем сильнее огонь.
	var reach := INSIDE if inner else FAR if float(lamp_def(piece).get("r", 0.0)) > 9.0 else SEE
	var spot := on and far < reach and G.sky.night > 0.02
	if spot and _halo == null:
		var d := lamp_def(piece)
		_halo = MeshInstance3D.new()
		_halo.mesh = _quad()
		_halo.material_override = G.mat("halo")
		_halo.position = _heart()
		_halo.scale = Vector3.ONE * (0.5 + float(d.r) * 0.055)
		_halo.set_instance_shader_parameter("tint", d.c)
		_halo.extra_cull_margin = 2.0
		Shade.cast(_halo, false)
		_body.add_child(_halo)
	if _halo:
		_halo.visible = spot


## Где горит, над низом модели.
func _heart() -> Vector3:
	var k: Dictionary = Lamps.KIND.get(piece.item, {})
	var z := -0.36 if piece.item == "lantern_post" else -0.16 if piece.item == "lantern_wall" else 0.0
	return Vector3(0, float(k.get("glow", 0.16)), z)


static var _sheet: QuadMesh = null


static func _quad() -> QuadMesh:
	if _sheet == null:
		_sheet = QuadMesh.new()
		_sheet.size = Vector2(2, 2)
	return _sheet


## Цело ли то, на чём висит или стоит.
func _held() -> bool:
	if piece.hid:
		return true  # дом стоит моделью: его стены то складывают, то убирают, и лампа тут ни при чём
	if piece.data.has("tie"):
		var rig: Rig = (piece.v as Vehicle).rig if piece.v else G.build.rig
		return rig.dirty or rig._by.has(int(piece.data.tie[0]))
	var host := get_parent() as Node3D
	if not piece.data.has("hold"):
		_find_hold(host)
	if piece.data.get("firm", false):
		return true
	var q: Array = piece.data.hold
	var at := host.global_transform * Vector3(q[0], q[1], q[2])
	if not G.ray(at, at + host.global_basis * Vector3(q[3], q[4], q[5]) * 0.16, G.SOLID).is_empty():
		return true
	if piece.v:
		return false
	# Стена на месте, а тела у неё ещё нет: участок просыпается по частям. Лампа падала сквозь такую стену, горящее масло проливалось - и
	# дом загорался сам собой.
	for id in G.build.structure.near(at, 0.3):
		var p: Build.Piece = G.build.parts.get(id)
		if p != null and p != piece and p.owner_id < 0 and p.node == null:
			return true
	return false


## Повешенное по чертежу само находит свою опору.
func _find_hold(host: Node3D) -> void:
	var z: float = {"hook": 0.24, "twig": 0.45}.get(_how, float(Lamps.KIND[piece.item].get("wall", 0.0)))
	var from := piece.xf * (_pivot.position + (Vector3(0, -0.04, 0) if _how == "hang" else Vector3(0, 0, z - 0.06)))
	var to := piece.xf.basis * (Vector3.UP if _how == "hang" else Vector3.BACK)
	if G.ray(host.global_transform * from, host.global_transform * (from + to * 0.16), G.SOLID).is_empty():
		piece.data.firm = true  # опоры лучом не нащупать: щель между брёвнами
	else:
		piece.data.hold = G.arr(from) + G.arr(to)


## Рея ходит, канат тянут - светильник за ними.
func _follow() -> void:
	if not piece.data.has("tie"):
		return
	var rig: Rig = (piece.v as Vehicle).rig if piece.v else G.build.rig
	var t: Array = piece.data.tie
	var q: Build.Piece = rig._by.get(int(t[0]))
	if q == null:
		return
	var at := rig.end(q, "a").lerp(rig.end(q, "b"), float(t[1])) if t.size() == 2 else (Rig.now(q) if Rig.soft(q) else q.xf) * Vector3(t[1], t[2], t[3])
	at -= piece.xf.basis * _pivot.position
	if at.distance_squared_to(piece.xf.origin) > 1e-4:
		Lamps.move(piece, Transform3D(piece.xf.basis, at))


func _swing(dt: float) -> void:
	if _how in ["arm", "wall", "in"]:
		return
	var up := Vector3.UP
	if _how in ["hang", "hook", "twig"]:
		dt = minf(dt, 0.06)
		var at := _pivot.global_position
		if _was != Vector3.INF and dt > 0.0:
			# Точку подвеса дёргает качка: отвес отстаёт от неё.
			var v := ((at - _was) / dt).limit_length(12.0)
			var soft := _vel.lerp(v, minf(1.0, dt * 4.0))
			var pull := ((soft - _vel) / dt).limit_length(5.0)
			_vel = soft
			var goal := Vector2(-pull.x, -pull.z) * 0.07
			if _open:
				var s := Time.get_ticks_msec() * 0.001 + piece.xf.origin.x
				var gust := G.sky.wind * (0.05 + 0.05 * sin(s * 1.3) + 0.03 * sin(s * 3.1))
				goal += Vector2(cos(s * 0.07), sin(s * 0.07)) * gust
			var arm := maxf(0.25, float(piece.data.get("len", 0.0)) + 0.25)
			var w := sqrt(9.8 / arm)
			_speed += ((goal - _sway) * w * w - _speed * w * 0.35) * dt
			_sway = (_sway + _speed * dt).limit_length(0.7)
		_was = at
		up = Vector3(-_sway.x, 1.0, -_sway.y).normalized()
	# В кольце лампа всегда ровная, как бы ни кренилось судно.
	var b := global_basis.orthonormalized()
	b = Basis(Quaternion(b.y, up)) * b
	if not _pivot.global_basis.is_equal_approx(b):  # висит спокойно - не трогаем: за подвесом движок двигает и модель, и огонь
		_pivot.global_basis = b
