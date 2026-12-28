class_name Spill
extends Node3D
## Россыпь: камни обвала, руда, ветки и кора упавшего дерева, пока они летят поодаль от игрока. Тела с формой и своим шагом физики у них нет:
## путь каждой - две-три дуги - находим один раз при рождении, дальше место берётся из времени, а рисует всех одна сетка на вид вещи.
## Легла - становится настоящей вещью: рядом с игроком сразу, прочие не спеша. Вид, число и место те же, что у вещей: образец снят с LooseItem.
## Тяжёлое (глыбы, брёвна) сюда не берут: оно катится, бьёт и мнёт ноги.

const CLEAR := 12.0  # ближе к игроку вещь сразу настоящая
const WAKE := 16.0  # подошли - лежачая становится вещью, чтобы её можно было взять
const BIRTHS := 4  # путей за кадр
const PULL := 9.8
const TICK := 0.06  # с: через столько щупаем путь
const HEAP := 0.22  # м: клетка кучи, в ней помним, докуда уже навалено


## Одна вещь.
class Bit:
	var st: Dictionary
	var own := false
	var lazy := false  # никому здесь не нужна: ждёт игрока
	var kind := ""
	var arcs: Array = []  # [откуда, скорость, сколько длится]
	var at := 0  # какая дуга идёт
	var t := 0.0
	var rest := Transform3D()  # как ляжет
	var axis := Vector3.RIGHT
	var spin := 0.0  # на сколько ещё повернётся, пока не ляжет
	var all := 0.0  # весь путь, с
	var gone := 0.0  # сколько уже летит


var _bits: Array[Bit] = []
var _births: Array[Array] = []  # [что, где, скорость, деревенское, не к спеху]
var _tops: Dictionary = {}  # клетка кучи -> верх
var _crowds: Dictionary = {}  # вид -> {node, bits, stale}
static var _kinds: Dictionary = {}  # вид -> {mesh, in, size, lift} или пусто: в россыпь не годится


func _init() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


static func _key(st: Dictionary) -> String:
	var d := st.duplicate()
	d.erase("n")
	return "%s %d" % [st.id, d.hash()]


## Образец вида: какой сеткой и с каким сдвигом рисует себя такая вещь. Пусто - ей нужно настоящее тело.
static func kind(st: Dictionary) -> Dictionary:
	var k := _key(st)
	if not _kinds.has(k):
		Laps.made(&"образец россыпи")
		var d: Dictionary = Items.get_def(st.id)
		if d.get("heavy", false) or d.get("shape", false) or st.get("lit", false) or st.has("load"):
			_kinds[k] = {}
			return {}
		var b := LooseItem.new()
		b.setup(st, G.loose.size_of(st))
		var m := b._mi
		var tint: Variant = G.dyed(m, "tint") if m else null
		var fit: bool = m != null and m.mesh != null and m.get_child_count() == 0 and m.material_override == G.mat("solid") and (tint == null or tint == Color.WHITE)
		fit = fit and b.mass <= 12.0
		_kinds[k] = {"mesh": m.mesh, "in": m.transform, "size": b._size, "lift": G.dyed(m, "lift")} if fit else {}
		b.free()
	return _kinds[k]


## Взять вещь в россыпь. Ложь - пусть падает сама.
func take(st: Dictionary, p: Vector3, vel: Vector3, own: bool, lazy: bool) -> bool:
	if G.player == null or p.distance_to(G.player.global_position) < CLEAR or not G.terrain.loaded(p) or kind(st).is_empty():
		return false
	_births.append([st, p, vel, own, lazy])
	return true


func step(dt: float) -> void:
	for i in mini(BIRTHS, _births.size()):
		_bear(_births.pop_front())
	if _bits.is_empty():
		if not _tops.is_empty() and _births.is_empty():
			_tops.clear()
		return
	var eye := G.player.global_position
	var turn: Array[Bit] = []  # кому пора стать вещью
	var gone: Bit = null  # кто остался далеко позади
	for b in _bits:
		if b.at < b.arcs.size():
			_fly(b, dt)
			continue
		b.t += dt
		if b.rest.origin.distance_squared_to(eye) < WAKE * WAKE:
			turn.push_front(b)
		elif not b.lazy:
			turn.append(b)
		elif gone == null and b.rest.origin.distance_squared_to(eye) > Loose.FAR * Loose.FAR:
			gone = b
	if gone != null:
		# Ушли: остаётся запись, как у любой далёкой вещи. Тело ради этого не заводим. А пока игрок не ушёл, лежачая ничего не стоит.
		_drop(gone)
		G.loose.away(gone.st, gone.rest, gone.own)
	for i in mini(turn.size(), 2 if not turn.is_empty() and turn[0].rest.origin.distance_squared_to(eye) < WAKE * WAKE else 1):
		_wake(turn[i])
	for k: String in _crowds.keys():
		_paint(k)


## Куда и как она упадёт.
func _bear(q: Array) -> void:
	var b := Bit.new()
	b.st = q[0]
	b.own = q[3]
	b.lazy = q[4]
	b.kind = _key(b.st)
	var size: Vector3 = kind(b.st).size
	var low := size.min_axis_index()
	var half := size[low] * 0.5
	var p: Vector3 = q[1]
	var v: Vector3 = q[2]
	var walls: bool = not G.build.structure.near(p, 6.0).is_empty()
	var n := Vector3.UP
	for i in 4:
		var hit := _land(p, v, walls)
		if hit.is_empty():
			break
		b.arcs.append([p, v, hit.t])
		b.all += float(hit.t)
		n = hit.n
		var by := v + Vector3(0, -PULL * float(hit.t), 0)  # с какой скоростью ударилась
		p = (hit.p as Vector3) + n * 0.03
		if n.y > 0.6 and i > 0 or n.y > 0.6 and by.length() < 1.5:
			break
		# Отскок глухой: в землю уходит почти всё.
		var into := n * by.dot(n)
		v = (by - into) * 0.45 - into * 0.22
	if b.arcs.is_empty() or n.y <= 0.6 or G.water.level(p) > p.y and G.water.covers(p + Vector3(0, 0.1, 0)):
		G.loose.real(b.st, q[1], q[2], b.own)  # летит в пропасть или в воду, висит на стене: тут нужно настоящее тело
		return
	var to := p if walls else _roll(p, half)
	var up := G.terrain.normal(to) if not walls else n
	if up.y < 0.6:
		up = Vector3.UP
	var cell := _cell(to)
	var top := maxf(to.y - 0.03, float(_tops.get(cell, -INF)))
	_tops[cell] = top + half * 1.5
	# Ложится плашмя: самая тонкая сторона - вверх.
	var a := G.rng.randf() * TAU
	var x := (Vector3(cos(a), 0, sin(a)) - up * Vector3(cos(a), 0, sin(a)).dot(up)).normalized()
	var z := x.cross(up)
	var axes := [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
	axes[low] = up
	axes[(low + 1) % 3] = x if low != 1 else z
	axes[(low + 2) % 3] = up.cross(x) if low != 1 else x
	var turned := Basis(axes[0], axes[1], axes[2])
	if turned.determinant() < 0.0:
		turned.x = -turned.x
	b.rest = Transform3D(turned.orthonormalized(), Vector3(to.x, top, to.z) + up * half)
	# Последняя дуга кончается ровно там, где вещь ляжет.
	var last: Array = b.arcs[-1]
	var long := maxf(maxf(float(last[2]), 0.05), b.rest.origin.distance_to(last[0]) / 5.0)  # скатилась в сторону - не скачком
	b.all += long - float(last[2])
	last[1] = (b.rest.origin - (last[0] as Vector3) + Vector3(0, PULL * long * long * 0.5, 0)) / long
	last[2] = long
	b.axis = Vector3(G.rng.randf_range(-1, 1), G.rng.randf_range(-0.3, 0.3), G.rng.randf_range(-1, 1)).normalized()
	b.spin = G.rng.randf_range(2.0, 7.0) * minf(b.all, 1.5)
	_bits.append(b)
	if not _crowds.has(b.kind):
		_crowds[b.kind] = {"node": null, "bits": [], "stale": true}
	_crowds[b.kind].bits.append(b)
	_crowds[b.kind].stale = true


## Где дуга упрётся в землю или постройку: {p, n, t}. Землю спрашиваем у ядра: сетка её после обвала ещё старая.
func _land(p: Vector3, v: Vector3, walls: bool) -> Dictionary:
	var was := p
	var t := 0.0
	while t < 3.0:
		t += TICK
		var q := p + v * t + Vector3(0, -PULL * t * t * 0.5, 0)
		if walls:
			var r := G.ray(was, q, G.LAYER_BUILD)
			if not r.is_empty():
				return {"p": r.position, "n": r.normal, "t": t}
		if G.world.density(q) > 0.0:
			if t <= TICK:
				return {}  # родилась в земле
			var lo := t - TICK
			var hi := t
			for i in 4:
				var mid := (lo + hi) * 0.5
				if G.world.density(p + v * mid + Vector3(0, -PULL * mid * mid * 0.5, 0)) > 0.0:
					hi = mid
				else:
					lo = mid
			q = p + v * lo + Vector3(0, -PULL * lo * lo * 0.5, 0)
			return {"p": q, "n": G.terrain.normal(q), "t": lo}
		was = q
	return {}


static func _cell(p: Vector3) -> Vector3i:
	return Vector3i(floori(p.x / HEAP), floori(p.y / 2.0), floori(p.z / HEAP))


## На кучу камень не встаёт столбом: скатывается туда, где ниже.
func _roll(p: Vector3, half: float) -> Vector3:
	var best := p
	var y := maxf(p.y, float(_tops.get(_cell(p), -INF)))
	for i in 4:
		var next := best
		for d: Vector3 in [Vector3(HEAP, 0, 0), Vector3(-HEAP, 0, 0), Vector3(0, 0, HEAP), Vector3(0, 0, -HEAP)]:
			var q := best + d
			q.y = G.world.surface(q.x, q.z, y + 0.3) + 0.03
			var h := maxf(q.y, float(_tops.get(_cell(q), -INF)))
			if h < y - half and h > y - 1.2:
				y = h
				next = q
		if next == best:
			break
		best = next
	return best


func _fly(b: Bit, dt: float) -> void:
	b.t += dt
	b.gone += dt
	_crowds[b.kind].stale = true
	while b.at < b.arcs.size() and b.t >= float(b.arcs[b.at][2]):
		b.t -= float(b.arcs[b.at][2])
		b.at += 1
	if b.at >= b.arcs.size():
		b.t = 0.0


## Где она сейчас.
func _pose(b: Bit) -> Transform3D:
	if b.at >= b.arcs.size():
		return b.rest
	var a: Array = b.arcs[b.at]
	var left := clampf(1.0 - b.gone / maxf(b.all, 0.05), 0.0, 1.0)
	return Transform3D(Basis(b.axis, b.spin * left) * b.rest.basis, (a[0] as Vector3) + (a[1] as Vector3) * b.t + Vector3(0, -PULL * b.t * b.t * 0.5, 0))


func _paint(k: String) -> void:
	var c: Dictionary = _crowds[k]
	if not c.stale:
		return
	c.stale = false
	var bits: Array = c.bits
	if bits.is_empty():
		if c.node:
			(c.node as Node).queue_free()
		_crowds.erase(k)
		return
	var like: Dictionary = _kinds[k]
	var f := PackedFloat32Array()
	f.resize(bits.size() * 12)
	var i := 0
	for b: Bit in bits:
		var x: Transform3D = _pose(b) * (like.in as Transform3D)
		var m := x.basis
		var o := x.origin
		f[i] = m.x.x
		f[i + 1] = m.y.x
		f[i + 2] = m.z.x
		f[i + 3] = o.x
		f[i + 4] = m.x.y
		f[i + 5] = m.y.y
		f[i + 6] = m.z.y
		f[i + 7] = o.y
		f[i + 8] = m.x.z
		f[i + 9] = m.y.z
		f[i + 10] = m.z.z
		f[i + 11] = o.z
		i += 12
	var n: MultiMeshInstance3D = c.node
	if n == null:
		n = G.many()
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = like.mesh
		n.multimesh = mm
		n.material_override = G.mat("solid")
		n.set_instance_shader_parameter("lift", like.lift)
		Shade.cast(n, bits[0].rest.origin.distance_to(G.player.global_position) < Shade.REACH + 5.0, false, true)
		add_child(n)
		c.node = n
	if n.multimesh.instance_count != bits.size():
		n.multimesh.instance_count = bits.size()
	n.multimesh.buffer = f


## Лежачая становится вещью: на том же месте, той же стороной вверх.
func _wake(b: Bit) -> void:
	_drop(b)
	var it := G.loose.spawn(b.st, b.rest, Vector3.ZERO, true)
	if b.own:
		it.set_meta("own", true)
	it._settle()


func _drop(b: Bit) -> void:
	_bits.erase(b)
	_crowds[b.kind].bits.erase(b)
	_crowds[b.kind].stale = true


## В запись - так, будто всё уже легло.
func save() -> Array:
	var out := []
	for b in _bits:
		out.append([b.st, G.xf_arr(b.rest), true, b.own])
	for q in _births:
		out.append([q[0], G.xf_arr(Transform3D(Basis.IDENTITY, q[1])), false, q[3]])
	return out


## Сколько ещё летит и сколько лежит: проверкам.
func count() -> Vector2i:
	var fly := _bits.filter(func(b: Bit) -> bool: return b.at < b.arcs.size()).size() + _births.size()
	return Vector2i(fly, _bits.size() + _births.size() - fly)
