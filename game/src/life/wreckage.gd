class_name Wreckage
extends RefCounted
## Разбитые ядрами дома: огонь в проломах и обломки вокруг. Это только вид. Весь огонь рисуется одним множеством, обломки - четырьмя, сколько бы
## домов ни разбили, и только рядом с игроком: дальше их не разглядеть. Обломки каждого дома всегда на тех же местах, поэтому в запись
## они не идут: их видно по самому дому (Ruins.shelled), а поставят его заново - не станет и их.

const BURN := 80.0  # с: столько горит разбитый дом
const HOT := 14  # домов горит сразу
const TONGUES := 6  # языков огня на дом
const SEE := 75.0  # обломки видно отсюда
const MOST := 640  # обломков сразу
const STEP := 12.0  # прошёл столько - обломки раскладываем заново
const KINDS: Array[String] = ["block", "beam", "plank", "log"]
const SIZE: Array[Vector3] = [Vector3(0.5, 0.32, 0.4), Vector3(1.9, 0.2, 0.2), Vector3(1.5, 0.06, 0.26), Vector3(1.6, 0.28, 0.28)]

var _hot: Array = []  # {at: [места языков], r, t}
var _flames: MultiMeshInstance3D = null
var _flick := 0.0
var _glow: Array[Node3D] = []
var _bits: Array[MultiMeshInstance3D] = []
var _made: Dictionary = {}  # дом -> [[вид, место, цвет]...]
var _at := Vector3.INF
var _sum := 0
var _look := 0.0


## Дом занялся: f - его место, s - след, tall - до какой высоты огонь.
func kindle(f: Transform3D, s: Vector2, tall: float, k := 1.0) -> void:
	var at := []
	for i in roundi(TONGUES * k):
		at.append([f * Vector3(G.rng.randf_range(-0.42, 0.42) * s.x, G.rng.randf_range(0.2, 0.75) * tall, G.rng.randf_range(-0.42, 0.42) * s.y), G.rng.randf_range(1.5, 2.9)])
	if _hot.size() >= HOT:
		_hot.pop_front()
	_hot.append({"at": at, "t": BURN * G.rng.randf_range(0.7, 1.1), "o": f.origin})


func busy() -> bool:
	return not _hot.is_empty() or _sum != 0


func tick(dt: float) -> void:
	_burn(dt)
	_look -= dt
	if _look < 0.0:
		_look = 0.7
		_litter()


func _burn(dt: float) -> void:
	if _hot.is_empty():
		if _flames:
			_flames.queue_free()
			_flames = null
			for n in _glow:
				n.queue_free()
			_glow.clear()
		return
	for h: Dictionary in _hot.duplicate():
		h.t = float(h.t) - dt
		if h.t < 0.0:
			_hot.erase(h)
	_flick -= dt
	if _flick > 0.0:
		return
	_flick = 0.09
	if _flames == null or not is_instance_valid(_flames):
		_flames = G.many()
		_flames.material_override = G.mat("multi")
		Shade.cast(_flames, false)
		var m := MultiMesh.new()
		m.transform_format = MultiMesh.TRANSFORM_3D
		m.mesh = G.mesh("flame")
		m.instance_count = HOT * TONGUES
		_flames.multimesh = m
		_flames.custom_aabb = AABB(Vector3(-600, -60, -600), Vector3(1200, 200, 1200))
		G.game.add_child(_flames)
		for i in 2:
			var n := Node3D.new()
			G.game.add_child(n)
			Glow.make(n, Color(1.0, 0.62, 0.34), 14.0, 2.6)
			_glow.append(n)
	var mm := _flames.multimesh
	var n := 0
	for h: Dictionary in _hot:
		var k := clampf(float(h.t) / 14.0, 0.0, 1.0)  # догорая, оседает
		for q: Array in h.at:
			if n < mm.instance_count:
				var r := float(q[1]) * (0.35 + 0.65 * k)
				mm.set_instance_transform(n, Transform3D(Basis(Vector3.UP, G.rng.randf() * TAU).scaled(Vector3(r * G.rng.randf_range(0.8, 1.1), r * G.rng.randf_range(0.85, 1.35), r * G.rng.randf_range(0.8, 1.1))), q[0]))
				n += 1
	mm.visible_instance_count = n
	# Отсвет - только у двух ближайших.
	var me := G.player.global_position
	var near := _hot.duplicate()
	near.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return (a.o as Vector3).distance_squared_to(me) < (b.o as Vector3).distance_squared_to(me))
	for i in _glow.size():
		_glow[i].visible = i < near.size() and (near[i].o as Vector3).distance_to(me) < 60.0
		if _glow[i].visible:
			_glow[i].global_position = (near[i].o as Vector3) + Vector3(0, 2.4, 0)


# --- обломки


func _litter() -> void:
	var me := G.player.global_position
	var near := []
	for id: String in G.folk.quarter.towns:
		var t: Quarter.Town = G.folk.quarter.towns[id]
		if (t.v.get("shelled", {}) as Dictionary).is_empty():
			continue
		for k: String in t.v.shelled:
			var i := int(k)
			if i >= (t.v.lots as Array).size():
				continue
			var l: Array = t.v.lots[i]
			var d := Vector2(float(l[0]) - me.x, float(l[2]) - me.z).length()
			if d < SEE and int(l[6]) == 1 and Ruins.shelled(l[4]):
				near.append([d, "%s:%d:%d" % [id, i, Ruins.stage(l[4])], l])
	var sum := hash(near.map(func(e: Array) -> String: return e[1])) if not near.is_empty() else 0
	if sum == _sum and (sum == 0 or _at.distance_to(me) < STEP):
		return
	if near.is_empty():
		for n in _bits:
			n.queue_free()
		_bits.clear()
		_made.clear()
		_sum = 0
		return
	_sum = sum
	_at = me
	near.sort()
	var piles: Array = [[], [], [], []]
	var n := 0
	var keep := {}
	for e: Array in near:
		if n >= MOST:
			break
		if not _made.has(e[1]):
			_made[e[1]] = _strew(e[2], hash(e[1]))
		keep[e[1]] = _made[e[1]]
		for q: Array in _made[e[1]]:
			(piles[q[0]] as Array).append(q)
		n += (_made[e[1]] as Array).size()
	_made = keep
	if _bits.is_empty():
		for i in KINDS.size():
			var node := G.many()
			node.material_override = G.mat("multi")
			Shade.cast(node, false)
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_colors = true
			mm.mesh = G.mesh(Build.far_mesh(KINDS[i], Items.get_def(KINDS[i]).part.mesh))
			node.multimesh = mm
			G.game.add_child(node)
			_bits.append(node)
	for i in KINDS.size():
		var mm := _bits[i].multimesh
		var list: Array = piles[i]
		if mm.instance_count < list.size():
			mm.instance_count = list.size() + 60
		mm.visible_instance_count = list.size()
		_bits[i].global_position = me
		for k in list.size():
			var x: Transform3D = list[k][1]
			mm.set_instance_transform(k, Transform3D(x.basis, x.origin - me))
			mm.set_instance_color(k, list[k][2])
		_bits[i].custom_aabb = AABB(Vector3(-SEE - 12.0, -40, -SEE - 12.0), Vector3(SEE * 2.0 + 24.0, 80, SEE * 2.0 + 24.0))


## Что разлетелось вокруг дома: чем сильнее разбит, тем больше и дальше.
static func _strew(l: Array, seed_: int) -> Array:
	var rnd := RandomNumberGenerator.new()
	rnd.seed = seed_
	var f := Quarter.xf(l)
	var s := Quarter.size_of(Ruins.plain(l[4]))
	var stony: bool = (l[4] as String)[0] in ["s", "p"]
	var n: int = [12, 26, 40][clampi(Ruins.stage(l[4]) - 1, 0, 2)]
	var out := []
	for i in n:
		# По краю следа и дальше: от стен летит наружу.
		var a := rnd.randf() * TAU
		var d := Vector2(cos(a), sin(a))
		var edge := minf(s.x * 0.5 / maxf(absf(d.x), 0.01), s.y * 0.5 / maxf(absf(d.y), 0.01))
		var p := f * Vector3(d.x * (edge + 0.7 + absf(rnd.randfn(0.0, 1.7))), 0, d.y * (edge + 0.7 + absf(rnd.randfn(0.0, 1.7))))
		if G.world.water_level(p.x, p.z) > -900.0:
			continue
		p.y = G.world.top(p.x, p.z)
		var luck := rnd.randf()
		var k := (0 if luck < 0.6 else 1 if luck < 0.8 else 2) if stony else (3 if luck < 0.3 else 1 if luck < 0.55 else 2 if luck < 0.9 else 0)
		var tile := k == 0 and rnd.randf() < 0.3
		var size := SIZE[k] * rnd.randf_range(0.6, 1.25) if not tile else Vector3(0.34, 0.06, 0.24)
		var tilt := rnd.randf_range(-0.35, 0.35) if k > 0 else rnd.randf_range(-0.7, 0.7)
		var turn := Basis(Vector3.UP, rnd.randf() * TAU) * Basis(Vector3.BACK, tilt) * Basis(Vector3.RIGHT, rnd.randf_range(-0.4, 0.4))
		p.y += size.y * 0.35 + absf(sin(tilt)) * size.x * 0.32
		var c := Color("b5563c") if tile else Color.WHITE.lerp(Color("57504a"), rnd.randf_range(0.0, 0.75) if rnd.randf() < 0.5 else 0.0)
		out.append([k, Transform3D(turn * Basis.from_scale(size), p), c])
	return out


func clear() -> void:
	_hot.clear()
	_made.clear()
	_sum = 0
	_at = Vector3.INF
	for n: Variant in [_flames] + _glow + _bits:
		if is_instance_valid(n):
			(n as Node).queue_free()
	_flames = null
	_glow.clear()
	_bits.clear()
