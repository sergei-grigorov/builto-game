class_name Footing
extends RefCounted
## Что рядом с игроком вдавлено в землю: дома, деревья, пни, валуны, столбы, колодцы, очаги. У них земля поднимается валиком
## и круглой кромкой заворачивается вниз, будто всё это поставили в глину. Лепит валик ядро, вместе с мелкой сеткой земли,
## см. Bumps и relief.cpp. Здесь только список, чего и где; он помнит участки, где ничего не менялось.

const AROUND := 16.0
const OUT := 1.8  # дальше от стены дома валика уже нет

var list: Array = []  # [квадрат на земле, десять чисел для ядра]
var _built: Dictionary = {}  # участок построек -> [по чему узнаём, что он прежний, список]
var _grown: Dictionary = {}  # клетка растений -> то же


func tick(eye: Vector3) -> void:
	var out := []
	if G.build != null:
		for k: Vector3i in G.build._regions:
			if absf((k.x + 0.5) * Build.REGION - eye.x) > AROUND + 8.0 or absf((k.z + 0.5) * Build.REGION - eye.z) > AROUND + 8.0:
				_built.erase(k)
				continue
			var r: Dictionary = G.build._regions[k]
			if not r.live or not r.get("seen", false):
				continue  # дома ещё не видно: валик вокруг пустого места торчал бы тёмным рваным краем
			var ids: Array = (r.roots as Dictionary).keys()  # не весь участок: в городе на нём тысячи деталей, а в земле стоят единицы
			var was: Array = _built.get(k, [0, []])
			if was[0] != hash(ids):
				was = [hash(ids), _pieces(ids)]
				_built[k] = was
			out.append_array(was[1])
	if G.flora != null:
		var c := Flora.cell(eye)
		for k: Vector2i in _grown.keys():
			if maxi(absi(k.x - c.x), absi(k.y - c.y)) > 2:
				_grown.erase(k)
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				var k := c + Vector2i(dx, dz)
				var q: Dictionary = G.flora._near.get(k, {})
				if q.is_empty():
					continue
				var was: Array = _grown.get(k, [null, []])
				if not is_same(was[0], q.items):
					was = [q.items, _plants(q.items, k)]
					_grown[k] = was
				out.append_array(was[1])
	if G.fires != null:
		for f: Fire in G.fires.list:
			if is_instance_valid(f) and f.is_inside_tree() and f.global_position.distance_to(eye) < AROUND and absf(f.global_position.y - G.world.height(f.global_position.x, f.global_position.z)) < 0.3:
				out.append(ring(f.global_position, 0.62, 0.45))
	list = out


## Пня или валуна больше нет: земля вокруг него сразу лепится ровной. Список новый - прежний ещё читают рабочие потоки.
func forget(p: Vector3) -> void:
	list = list.filter(func(q: Array) -> bool: return q[1][8] <= 0.0 or absf(q[1][0] - p.x) > 0.02 or absf(q[1][1] - p.z) > 0.02)
	_grown.erase(Flora.cell(p))


## Может ли деталь стоять в земле: цоколь, колодец, столб. Остальных незачем и перебирать, см. Build.place.
static func counts(p: Build.Piece) -> bool:
	return p.item in ["block", "ashlar", "well"] or p.size.x > 0.8 and absf(p.xf.basis.x.y) > 0.94 and maxf(p.size.y, p.size.z) < 0.6


static func _pieces(ids: Array) -> Array:
	var out := []
	for id: int in ids:
		var p: Build.Piece = G.build.parts.get(id)
		if p == null or p.v != null:
			continue
		var b := p.xf.basis
		var o := p.xf.origin
		if is_slab(p) or p.item == "well":
			var x := G.flat(b.x).normalized()
			var h := Vector2(p.size.x, p.size.z) * 0.5
			var r := Vector2(absf(x.x) * h.x + absf(x.y) * h.y, absf(x.y) * h.x + absf(x.x) * h.y) + Vector2.ONE * OUT
			out.append([Rect2(G.flat(o) - r, r * 2.0), PackedFloat32Array([o.x, o.z, x.x, x.y, h.x, h.y, o.y + p.size.y * 0.5, o.y - p.size.y * 0.5, 0.0, 1.0 if p.item != "well" else 0.7])])
		elif p.size.x > 0.8 and absf(b.x.y) > 0.94 and maxf(p.size.y, p.size.z) < 0.6:
			var foot := o - Vector3(0, p.size.x * 0.5, 0)
			if absf(foot.y - G.world.height(o.x, o.z)) < 1.2 and foot.y < G.world.height(o.x, o.z) + 0.1:
				var r := maxf(p.size.y, p.size.z) * 0.5
				out.append(ring(Vector3(o.x, G.world.height(o.x, o.z), o.z), r + 0.01, clampf(r * 2.6, 0.32, 0.6)))
	return out


static func _plants(items: Array, k: Vector2i) -> Array:
	var out := []
	var all := items.duplicate()
	for id: String in G.flora._stump_cells.get(k, []):
		all.append(G.flora.stumps[id].it)
	for it: Dictionary in all:
		if G.flora.gone.has(it.id) and not G.flora.stumps.has(it.id):
			continue  # уже убрали, а клетку перерисуют вместе с ямой
		var d: Dictionary = FloraDefs.LIST[it.k]
		var r := 0.0
		if d.t == "tree":
			r = float(Flora.trunk_of(it).r) * 1.72 * float(it.s)  # с корнями у земли, см. Flora.trunk_radius
		elif d.has("r"):
			r = float(d.r) * float(it.s) * (0.9 if d.t == "rock" else 1.0)
		if r > 0.08:
			out.append(ring(it.p, r, clampf(r * 1.6, 0.35, 0.9)))
	return out


## Круглое: ствол, валун, столб. p - место на земле, k - во сколько раз валик меньше, чем у дома.
static func ring(p: Vector3, r: float, k: float) -> Array:
	var w := r + OUT * k
	return [Rect2(p.x - w, p.z - w, w * 2.0, w * 2.0), PackedFloat32Array([p.x, p.z, 1.0, 0.0, 0.0, 0.0, p.y + 1.2, p.y - 0.4, r, k])]


static func is_slab(p: Build.Piece) -> bool:
	return p.item in ["block", "ashlar"] and p.size.x > 1.4 and p.size.z > 1.4 and p.size.y >= 0.36 and p.xf.basis.y.y > 0.95


## Числа для ядра о том, что стоит у этого квадрата земли.
static func near(all: Array, at: Vector3, side: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var box := Rect2(at.x, at.z, side, side)
	for s: Array in all:
		if (s[0] as Rect2).intersects(box):
			out.append_array(s[1])
	return out
