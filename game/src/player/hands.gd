class_name Hands
extends Node3D
## Руки от первого лица. Вся сцена рук уменьшена и стоит у самого глаза - так инструмент не проходит сквозь стены.

const K := 0.34

var _r: Node3D
var _l: Node3D
var _ar: MeshInstance3D
var _al: MeshInstance3D
var _ri: Node3D
var _li: Node3D
var _rid := "-"
var _rc := ""
var _lid := "-"
var _kind := ""
var _t := 0.0
var _dur := 0.0
var _hit := false
var _fn := Callable()
var _bob := 0.0
var _sway := Vector2.ZERO
var _equip := 0.0
var _drawn := 0.0
var _two := false
var _tool := ""
var _join := 0.0
var _light: Glow
var _top: Node3D  # плечо
var _both: Node3D  # то, что держат двумя руками перед собой
var pull := 0.0  # натяжение лука 0..1
var _bound := 0.0  # запястья связаны и сведены вместе: см. Culprit
var _cord: Node3D = null
var turns := 0  # какой по счёту взмах
var _rope := 0.0  # обе руки на верёвке, см. Hawser
var _pole := 0.0  # обе руки на шесте, см. Poling
var _along := Vector2(0.0, 0.92)  # где по верёвке правая и левая: 0 - у пояса, 1 - на вытянутой руке
var _from := Vector2(0.0, 0.92)
var _lift := Vector2.ZERO
var _seen := -1
var _way := Transform3D.IDENTITY  # как идёт верёвка у рук; отпустил - руки опускаются от неё
var _coil: MeshInstance3D = null
var busy: bool:
	get: return _dur > 0.0

## Ноль руки - где в ней зажато древко, само древко идёт вдоль y. Покой: топор и лопата стоят чуть влево, костяшки внутрь.
const REST_R := Vector3(0.275, -0.250, -0.62)
const REST_L := Vector3(-0.285, -0.270, -0.60)
const ROT_R := Vector3(-0.05, 0.72, 0.19)
const ROT_L := Vector3(-0.05, -0.72, -0.19)
## Инструменты, за которые берутся двумя руками.
const TWO: Array[String] = ["axe", "shovel", "pick", "hoe", "sledge", "scythe", "spear", "paddle"]
## Взмахи: замах и удар - сдвиг и поворот от покоя.
const SWING: Dictionary = {
	"chop": [Vector3(0.05, 0.20, 0.10), Vector3(0.80, -0.30, -0.42), Vector3(-0.30, 0.02, -0.18), Vector3(-1.05, 0.45, 0.72)],
	"dig": [Vector3(-0.06, 0.12, 0.12), Vector3(-0.55, -0.35, 0.04), Vector3(-0.20, -0.06, -0.34), Vector3(-1.55, -0.62, 0.10)],
	"scoop": [Vector3(-0.10, 0.10, -0.06), Vector3(0.20, -0.62, -1.00), Vector3(-0.17, -0.09, -0.26), Vector3(-0.60, -0.55, -1.25)],
	"stab": [Vector3(0.04, 0.05, 0.22), Vector3(-0.95, -0.55, 0.0), Vector3(-0.17, 0.10, -0.42), Vector3(-1.25, -0.62, 0.05)],
	"strike": [Vector3(-0.02, 0.14, 0.02), Vector3(0.45, -0.20, -0.20), Vector3(-0.24, 0.02, -0.12), Vector3(-0.60, 0.30, 0.40)],
	"take": [Vector3(-0.04, 0.02, 0.05), Vector3(0.0, -0.50, -0.40), Vector3(-0.19, 0.10, -0.32), Vector3(-0.35, -0.62, -0.85)],
	"shake": [Vector3(0.0, 0.0, 0.10), Vector3(0.10, -0.10, 0.0), Vector3(-0.06, 0.04, -0.14), Vector3(-0.15, 0.10, 0.0)],
	"put": [Vector3(-0.05, 0.06, 0.06), Vector3(0.10, -0.40, -0.20), Vector3(-0.18, 0.05, -0.34), Vector3(-0.45, -0.60, -0.10)],
}


func _ready() -> void:
	scale = Vector3.ONE * K
	_r = Node3D.new()
	_l = Node3D.new()
	add_child(_r)
	add_child(_l)
	_ar = _arm(_r)
	_al = _arm(_l)
	_both = Node3D.new()
	add_child(_both)
	_top = Node3D.new()
	add_child(_top)
	_light = Glow.make(self, Color.WHITE, 6.0, 1.0)
	_light.visible = false


func _arm(p: Node3D) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.material_override = G.mat("person:hand")
	m.mesh = G.mesh("arm_r" if p == _r else "arm_l")
	Shade.cast(m, false)
	p.add_child(m)
	return m


func shirt(c: Color) -> void:
	_ar.set_instance_shader_parameter("shirt", c)
	_al.set_instance_shader_parameter("shirt", c)
	if G.player and G.player.body and not G.player.bag.wear.body.is_empty():
		G.player.body.shirt(c)  # своя куртка поверх формы


## Взять в руки то, что лежит в петле.
func refresh() -> void:
	var b := G.player.bag
	var suit := Dress.mine()
	var c := Dress.sleeve(suit)
	if G.player.body:
		G.player.body.don(suit)
	if not b.wear.body.is_empty():
		c = {"coat_fur": Color("7a5a3e"), "coat_leather": Color("8a5a34"), "shirt": Color("c9b48a")}.get(b.wear.body.id, c)
	shirt(c)
	var r := b.hand()
	var id: String = "" if r.is_empty() else r.id
	if id + str(r.get("c", "")) != _rid + _rc:
		_rid = id
		_rc = str(r.get("c", ""))
		_equip = 1.0
		if _ri:
			_ri.queue_free()
			_ri = null
		_two = false
		if on_shoulder(r):
			_tool = ""
		if id != "":
			_ri = _load(r) if on_shoulder(r) else _hold(r, _both if Items.get_def(id).get("heavy", false) else _r)
			G.snd.ui("equip", -18.0)
	id = "" if b.left.is_empty() else b.left.id
	if id != _lid:
		_lid = id
		if _li:
			_li.queue_free()
			_li = null
		if id != "":
			_li = _hold(b.left, _l)
	_lamp()


func _lamp() -> void:
	var on := false
	for s: Dictionary in [G.player.bag.left, G.player.bag.hand()]:
		if s.is_empty():
			continue
		var d := Items.get_def(s.id)
		if d.has("light") and s.get("lit", d.light.get("flame", false) == false and d.c == "raw"):
			_light.color = d.light.c
			_light.reach = d.light.r
			_light.power = d.light.e
			on = true
			break
	_light.visible = on
	for m: Node in find_children("*", "MeshInstance3D", true, false):
		(m as MeshInstance3D).layers = 2


func lit() -> bool:
	return _light.visible


## Носят на плече: длинное дерево и туши.
static func on_shoulder(st: Dictionary) -> bool:
	if st.is_empty():
		return false
	if st.id == "carcass" or st.id == "waterbutt" or Cargo.is_cargo(st.id) and not st.id in Cargo.OPEN:
		return true
	var d := Items.get_def(st.id)
	if not d.has("part") or d.part.stuff != "wood":
		return false
	if st.id in ["keel", "mast", "yard", "boom", "rib"]:
		return true
	return d.part.get("round", false) and d.part.size.y > 0.15 and float(st.get("l", d.part.size.x)) > 1.2 or st.id == "beam" and float(st.get("l", d.part.size.x)) > 1.6


## Ноша на правом плече в свою величину: у бревна видно конец впереди, туша свисает вдоль плеча.
func _load(st: Dictionary) -> Node3D:
	var n := Node3D.new()
	_top.add_child(n)
	if st.id == "carcass":
		var q := Creature.prop(st.kind, st.get("bare", false), float(st.get("meat", 1)) / Remains.full(st.kind))
		n.add_child(q)
		var m: Dictionary = G.meta.animals[st.kind]
		var k := minf(1.0, 0.95 / float(m.len)) * float(st.get("grown", 1.0))
		q.scale = Vector3.ONE * k
		# Брюхом на плече, ноги свисают по бокам, морда вперёд.
		q.rotation = Vector3(0.10, 0.12, -0.25)
		q.position = Vector3(0.24, -float(m.h) * k * 0.95, -0.16)
		return n
	if Cargo.is_cargo(st.id) or Stock.has(st.id):
		# Бочонок, тюк или ящик держат на плече одной рукой, боком к себе.
		var m := G.item_model(st, n, false)
		var a := m.mesh.get_aabb()
		m.rotation = Vector3(0, PI * 0.5, 0) if st.id != "keg" else Vector3(PI * 0.5, 0, 0)
		# У самой щеки полный размер закрыл бы пол-экрана: показываем меньше и чуть позади плеча.
		m.scale *= 0.62
		m.position = Vector3(0.26, 0.02, -0.16) - Basis.from_euler(m.rotation) * ((a.position + a.size * 0.5) * m.scale)
		for q: Node in n.find_children("*", "MeshInstance3D", true, false):
			if (q as MeshInstance3D).material_override == G.mat("solid"):
				(q as MeshInstance3D).material_override = G.mat("solid:hand")
		return n
	for i in mini(int(st.get("n", 1)), 3):
		var m := G.item_model(st, n, false)
		var s := m.scale
		var a := m.mesh.get_aabb()
		var size := a.size * s
		m.rotation.y = PI * 0.5
		m.position = Vector3([0.0, size.z * 0.95, size.z * 0.48][i], [0.0, 0.0, size.y * 0.82][i], 0) - Basis(Vector3.UP, PI * 0.5) * ((a.position + a.size * 0.5) * s) - Vector3(0, 0, size.x * 0.06)
	for q: Node in n.find_children("*", "MeshInstance3D", true, false):
		if (q as MeshInstance3D).material_override == G.mat("solid"):
			(q as MeshInstance3D).material_override = G.mat("solid:hand")
	return n


func _hold(st: Dictionary, parent: Node3D) -> Node3D:
	var d := Items.get_def(st.id)
	var n := Node3D.new()
	parent.add_child(n)
	var m := G.item_model(st, n, false)
	var a := m.mesh.get_aabb()
	var s := m.scale
	var size := a.size * s
	var kind: String = d.get("tool", {}).get("kind", "")
	var hand := parent != _l
	if hand:
		_tool = kind
		_two = kind in TWO
	if kind != "" and kind not in ["rock", "bucket", "water", "stick", "gun", "bow", "bellows"]:
		# Рукоять зажата в конце руки; лопату видно лицом.
		n.rotation.y = -0.50 if kind in ["shovel", "hoe"] else 0.0
	elif kind == "gun":
		n.rotation.y = -(ROT_R.y if hand else ROT_L.y)
		n.position = Vector3(0, 0.02, -0.02)
	elif kind == "bow":
		n.position = Vector3(0, 0, -0.01)
	else:
		# Прочее лежит на конце руки: мелочь целиком, крупное уменьшено.
		var big := maxf(size.x, maxf(size.y, size.z))
		var k := clampf(0.30 / maxf(big, 0.01), 0.10, 1.25)
		if d.has("part") and big > 1.0 and not d.part.get("real", false):
			k = 0.42
			n.rotation = Vector3(0.1, deg_to_rad(52), 0.05)
		m.scale = s * k
		m.position = -(a.position + a.size * 0.5) * s * k
		n.position = Vector3(-0.02, 0.066 + size.y * k * 0.42, -0.03)
		if parent == _both:
			m.scale = s * 0.80
			m.position = -(a.position + a.size * 0.5) * s * 0.80
			n.position = Vector3.ZERO
	for q: Node in n.find_children("*", "MeshInstance3D", true, false):
		(q as MeshInstance3D).material_override = G.mat("solid:hand") if (q as MeshInstance3D).material_override == G.mat("solid") else (q as MeshInstance3D).material_override
	if d.get("light", {}).get("flame", false) and st.get("lit", false):
		var f := G.model("flame_small", n, false)
		f.position = Vector3(0, a.end.y - 0.02, 0)
	elif Lamps.has(st.id) and st.get("lit", false):
		Lamps.flames(st.id, m)
	return n


func redraw() -> void:
	_rid = "-"
	_lid = "-"
	refresh()


## Обе руки на верёвке от груза. Перехват: дальняя тянет к поясу, ближняя тем временем уходит вперёд, и так по очереди.
func _on_rope(p: Player, dt: float) -> void:
	var tug := p.acts.tug
	var on := tug.in_hands() and _bound <= 0.0 and not (_dur > 0.0 and _kind != "haul")
	_rope = move_toward(_rope, 1.0 if on else 0.0, dt * 5.0)
	if _coil:
		_coil.visible = _rope > 0.5
	if _rope <= 0.0:
		if phase("pole") < 0.0:
			p.lean = move_toward(p.lean, 0.0, dt * 3.0)
		return
	if tug.busy():
		_way = tug.frame()
	var ph := phase("haul")
	var want := 0.0
	if ph >= 0.0:
		if _seen != turns:
			_seen = turns
			_from = _along
		var s := Hawser.grip(ph)
		var right := _from.x >= _from.y  # чья очередь тянуть
		_along = Vector2(lerpf(_from.x, 0.0 if right else 1.0, s), lerpf(_from.y, 1.0 if right else 0.0, s))
		var up := sin(s * PI) * 0.085
		_lift = Vector2(0.0 if right else up, up if right else 0.0)
		want = 0.55 + 0.45 * sin(ph * PI)
	else:
		_lift = _lift.move_toward(Vector2.ZERO, dt * 0.6)
		if tug.hauling:
			want = 0.5
	p.lean = lerpf(p.lean, want * lerpf(1.0, 0.6, tug._sea), 1.0 - exp(-dt * 8.0))
	var f := _way
	f.origin += Vector3(-_sway.x, _sway.y - absf(cos(_bob)) * 0.008, 0)
	var k := smoothstep(0.0, 1.0, _rope)
	for i in 2:
		var side := 1.0 if i == 0 else -1.0
		var arm := _grab(f, _along[i] * Hawser.REACH, side)
		arm.origin += Vector3(side * 0.35, 1.0, 0.0) * _lift[i]
		var n := _r if i == 0 else _l
		n.transform = n.transform.interpolate_with(arm, k)
	for n: Node3D in [_ri, _li]:
		if n and k > 0.5:
			n.visible = false
	if _coil == null:
		_coil = MeshInstance3D.new()
		_coil.material_override = G.mat("solid:hand")
		_coil.layers = 2
		Shade.cast(_coil, false)
		add_child(_coil)
	if tug.busy():
		_coil.mesh = Hawser.coil(tug.loops())
	_coil.transform = Transform3D(Basis(Vector3.UP, 0.5), f.origin + Vector3(0.085 * signf(f.origin.x), 0.03, -0.02))


## Обе руки на шесте: правая сверху, левая ниже.
func _on_pole(p: Player, dt: float) -> void:
	var ph := phase("pole")
	_pole = move_toward(_pole, 1.0 if ph >= 0.0 else 0.0, dt * 7.0)
	if _pole <= 0.0:
		return
	var f := p.acts.pole.frame()
	var k := smoothstep(0.0, 1.0, _pole)
	_r.transform = _r.transform.interpolate_with(_grab(f, 0.0, 1.0), k)
	_l.transform = _l.transform.interpolate_with(_grab(f, -0.34, -1.0), k)
	if _ri and k > 0.3:
		_ri.visible = false
	if ph >= 0.0:
		p.lean = lerpf(p.lean, -sin(clampf((ph - 0.30) / 0.60, 0.0, 1.0) * PI), 1.0 - exp(-dt * 9.0))


## Верёвка на запястьях: три витка. Что было в руках, пока не видно.
func _tie(dt: float) -> void:
	var on := G.folk != null and G.folk.culprit.tied()
	_bound = move_toward(_bound, 1.0 if on else 0.0, dt * 2.5)
	for n: Node3D in [_ri, _li]:
		if n:
			n.visible = _bound < 0.5
	if _bound <= 0.0:
		if _cord:
			_cord.queue_free()
			_cord = null
		return
	if _cord == null:
		_cord = Node3D.new()
		add_child(_cord)
		for i in 3:
			var o := MeshInstance3D.new()
			var t := TorusMesh.new()
			t.inner_radius = 0.052
			t.outer_radius = 0.070
			t.rings = 20
			t.ring_segments = 6
			o.mesh = Convoy.Bonds.soft(t)
			Convoy.Bonds.dye(o, Convoy.Bonds.ROPE)
			o.layers = 2
			Shade.cast(o, false)
			o.position = Vector3(0, 0, i * 0.020 - 0.020)
			o.rotation = Vector3(PI * 0.5 + 0.10 * (i - 1), 0, 0)
			o.scale = Vector3(2.0, 1.0, 1.0)
			_cord.add_child(o)
	_cord.visible = _bound > 0.6
	_cord.position = (_r.position + _l.position) * 0.5 + Vector3(0, 0.0, 0.10)


## Взмах: на середине движения вызывается fn.
func swing(kind: String, dur: float, fn: Callable) -> void:
	_kind = kind
	_dur = dur
	_t = 0.0
	_hit = false
	_fn = fn
	turns += 1


## Насколько прошёл взмах этого вида, 0..1. Нет его - -1.
func phase(kind: String) -> float:
	return minf(_t, 1.0) if _dur > 0.0 and _kind == kind else -1.0


func cancel() -> void:
	_dur = 0.0
	_fn = Callable()


## Ход взмаха: замах с задержкой, резкий удар, короткая остановка и возврат. Возвращает доли замаха и удара.
static func _beat(t: float) -> Vector2:
	if t < 0.40:
		return Vector2(1.0 - pow(1.0 - t / 0.40, 2.2), 0.0)
	if t < 0.52:
		var u := pow((t - 0.40) / 0.12, 1.7)
		return Vector2(1.0 - u, u)
	if t < 0.62:
		return Vector2(0.0, 1.0 - 0.06 * sin((t - 0.52) / 0.10 * PI))
	return Vector2(0.0, 1.0 - smoothstep(0.62, 1.0, t))


static func _ease(a: float, b: float, t: float) -> float:
	return smoothstep(a, b, t)


## Рука на древке: вокруг него она поворачивается так, чтобы локоть остался внизу сбоку. side: 1 - правая, -1 - левая.
static func _grab(r: Transform3D, along: float, side: float) -> Transform3D:
	var at := r.origin + r.basis.y * along
	var elbow := (Vector3(0.46 * side, -0.62, -0.10) - at).normalized()
	var up := r.basis.y if elbow.dot(r.basis.y) < 0.30 else -r.basis.y
	var out := (elbow - up * elbow.dot(up)).normalized()
	# Предплечье модели смотрит поперёк древка в сторону (0.40 * side, 0.62).
	var turn := atan2(0.40 * side, 0.62)
	var z := (out * cos(turn) - up.cross(out) * sin(turn)).normalized()
	return Transform3D(Basis(up.cross(z), up, z), at)


func _process(dt: float) -> void:
	var p := G.player
	if p == null:
		return
	var sp := p.ground_speed()
	_bob += dt * sp * 2.1
	_sway = _sway.lerp(p.turn_rate * 0.012, 1.0 - exp(-dt * 9.0))
	_equip = move_toward(_equip, 0.0, dt * 4.5)
	var amp := clampf(sp / 5.0, 0.0, 1.0) * 0.020
	var tm := Time.get_ticks_msec() * 0.001
	var b := Vector3(sin(_bob) * amp, -absf(cos(_bob)) * amp * 1.3 + sin(tm * 1.5) * 0.0035, 0)
	var rp := REST_R + b
	var lp := REST_L + Vector3(b.x, -b.y - amp * 1.3, 0)
	var rr := ROT_R + Vector3(0, 0, sin(_bob) * amp * 1.2)
	var lr := ROT_L + Vector3(0, 0, sin(_bob) * amp * 1.2)
	if _rid == "":
		rp += Vector3(0.06, -0.13, 0.0)
		rr += Vector3(-0.12, 0.05, 0.10)
	elif _tool in ["spear", "paddle", "rod"]:
		rr += Vector3(-0.70, -0.45, 0.0)
	elif _tool == "gun":
		rp += Vector3(-0.04, -0.02, 0.10)
	if _lid == "":
		lp += Vector3(-0.05, -0.30, 0.05)
		lr += Vector3(-0.75, 0.0, -0.25)
	rp.y -= _equip * 0.35
	rr.x -= _equip * 0.5
	var join := 0.0
	var heave := Vector3.ZERO
	if _dur > 0.0:
		_t += dt / _dur
		var t := minf(_t, 1.0)
		var mid := sin(t * PI)
		if SWING.has(_kind):
			var q: Array = SWING[_kind]
			var w := _beat(t)
			var idle := _kind == "shake" and _rid != ""  # толкают свободной рукой, занятая стоит на месте
			if not idle:
				rp += q[0] * w.x + q[2] * w.y
				rr += q[1] * w.x + q[3] * w.y
			if idle:
				lp = lp.lerp(REST_L, smoothstep(0.0, 0.25, t) * (1.0 - smoothstep(0.78, 1.0, t))) + (q[0] * w.x + q[2] * w.y) * Vector3(-1, 1, 1)
				lr = ROT_L + (q[1] * w.x + q[3] * w.y) * Vector3(1, -1, -1)
			elif _two and _kind != "stab":
				join = 1.0
			elif _kind == "scoop" or _kind == "shake" and _lid == "" or _kind == "take" and _rid == "" and _lid == "":
				# Обе ладони зачерпывают вместе.
				var low := REST_L + Vector3(-0.05, -0.30, 0.05)
				lp = low.lerp(REST_L, smoothstep(0.0, 0.25, t) * (1.0 - smoothstep(0.78, 1.0, t)))
				lp += (q[0] * w.x + q[2] * w.y) * Vector3(-1, 1, 1)
				lr = ROT_L + (q[1] * w.x + q[3] * w.y) * Vector3(1, -1, -1)
		match _kind:
			"rub":
				var w := sin(_t * TAU * 3.0)
				rp = Vector3(0.045, -0.16, -0.50 + w * 0.07)
				lp = Vector3(-0.045, -0.16, -0.50 - w * 0.07)
				rr = Vector3(-0.3, 0.2, 0.2)
				lr = Vector3(-0.3, -0.2, -0.2)
			"saw":
				var w := sin(_t * TAU * 2.0)
				rp += Vector3(-0.14, 0.02, -0.08 + w * 0.15)
				rr += Vector3(-1.1, -0.6, 0)
				lp = Vector3(-0.20, -0.22, -0.58)
			"eat":
				rp = rp.lerp(Vector3(0.05, -0.17, -0.36), sin(minf(t * 1.6, 1.0) * PI * 0.5)) + Vector3(0, sin(_t * TAU * 3.0) * 0.012, 0)
				rr += Vector3(0.25, 0.3, 0.2) * mid
			"cast":
				var w := _beat(t)
				rr += Vector3(1.0, 0, -0.2) * w.x + Vector3(-0.75, 0, 0.1) * w.y
				rp += Vector3(0, 0.12, 0.08) * w.x + Vector3(-0.05, 0.05, -0.12) * w.y
			"shoot":
				var kick := (1.0 - smoothstep(0.0, 0.6, t))
				rp += Vector3(0, 0.03, 0.12) * kick
				rr += Vector3(0.22, 0, 0) * kick
			"paddle":
				var w := _t * TAU
				rp += Vector3(-0.12 + sin(w) * 0.10, 0.06 + cos(w) * 0.07, -0.08)
				rr += Vector3(sin(w) * 0.45, 0, 0.5)
				join = 1.0
		if _rid == "boulder" and _kind in ["smash", "throw", "put"]:
			var w := _beat(t)
			var o: Vector3 = {"smash": Vector3(0, 0.36, 0.08), "throw": Vector3(0, 0.02, 0.18), "put": Vector3(0, 0.05, 0.04)}[_kind] * w.x + {"smash": Vector3(0, -0.02, -0.30), "throw": Vector3(0, 0.26, -0.40), "put": Vector3(0, -0.14, -0.24)}[_kind] * w.y
			heave = o
		if _kind == "strike" and _lid != "":
			lp += Vector3(0.14, 0.08, -0.06) * mid
		var at := 0.51
		if not _hit and _t >= at:
			_hit = true
			if _fn.is_valid():
				_fn.call()
		if _t >= 1.0:
			_dur = 0.0
	var bow := _rid == "bow"
	_drawn = lerpf(_drawn, pull, 1.0 - exp(-dt * 14.0))
	if bow or _rid == "musket":
		rp += Vector3(-0.17, 0.05, 0.0) * _drawn
		rr = rr.lerp(Vector3(0, 0.05, 0.10), _drawn)
		if bow:
			lp = lp.lerp(rp + Vector3(-0.10, 0.02, 0.10 + 0.22 * _drawn), _drawn)
		else:
			rp += Vector3(-0.07, 0.04, 0.0) * _drawn
	if _rid == "boulder":
		var at := Vector3(0.0, -0.33 - _equip * 0.30, -0.70) + b * 1.5 + heave
		_both.position = at + Vector3(-_sway.x, _sway.y, 0)
		rp = at + Vector3(0.265, -0.05, 0.03)
		lp = at + Vector3(-0.265, -0.05, 0.03)
		rr = ROT_R + Vector3(-0.25, -0.25, 0.10)
		lr = ROT_L + Vector3(-0.25, 0.25, -0.10)
	if _ri and _ri.get_parent() == _top:
		# Рука придерживает ношу снизу, на шаге она качается вместе с плечом.
		var at := Vector3(0.47, -0.27 - _equip * 0.4, -0.30) + b * 1.6
		_top.position = at + Vector3(-_sway.x, _sway.y, 0) * 0.5
		_top.rotation = Vector3(0.035 + sin(_bob) * amp * 0.5, 0.10, sin(_bob) * amp * 0.8)
		rp = at + Vector3(-0.03, -0.15, -0.36)
		rr = Vector3(0.75, 0.30, 0.55)
	_tie(dt)
	if _bound > 0.0:
		rp = rp.lerp(Vector3(0.062, -0.215, -0.50) + b * 1.4, _bound)
		lp = lp.lerp(Vector3(-0.062, -0.215, -0.50) + b * 1.4, _bound)
		rr = rr.lerp(Vector3(0.22, 0.34, 0.10), _bound)
		lr = lr.lerp(Vector3(0.22, -0.34, -0.10), _bound)
		join = 0.0
	rp += Vector3(-_sway.x, _sway.y, 0)
	lp += Vector3(-_sway.x, _sway.y, 0)
	_r.position = rp
	_l.position = lp
	_r.rotation = rr
	_l.rotation = lr
	if _dur > 0.0 and _tool != "" and _rid != "" and SWING.has(_kind):
		_ar.transform = _r.transform.affine_inverse() * _grab(_r.transform, 0.0, 1.0)
	else:
		_ar.transform = _ar.transform.interpolate_with(Transform3D.IDENTITY, 1.0 - exp(-dt * 14.0))
	# Вторая рука берётся за древко ниже первой.
	_join = move_toward(_join, join, dt * 9.0)
	if _join > 0.001 and _lid == "":
		_l.transform = _l.transform.interpolate_with(_grab(_r.transform, -0.21, -1.0), smoothstep(0.0, 1.0, _join))
	_on_rope(p, dt)
	_on_pole(p, dt)
	_light.position = lp + Vector3(0.1, 0.4, -0.3)
	if _light.visible:
		_light.power *= 1.0 + sin(Time.get_ticks_msec() * 0.021) * 0.004
	visible = p.active and not p.asleep and (p.vehicle == null or p.acts.hand_kind() == "paddle")
