class_name Cover
extends RefCounted
## Заслоны: стены, полы и скаты построек, сквозь которые ничего не видно. Движок пускает по ним лучи и не отдаёт видеочипу то, что
## за ними целиком: дома за домами, утварь за стеной, улицу за спиной комнаты. Сама стена - лист без толщины посередине детали, поэтому
## глаз не бывает внутри заслона, а окна и двери остаются дырами.

const KINDS: Array[String] = ["log", "log_birch", "log_clean", "beam", "plank", "plank_dark", "block", "brick", "adobe", "ashlar", "plaster", "thatch", "shingle", "tiles"]
const SOFT: Array[String] = ["trim", "gore", "shop", "awn", "wares", "bar", "ring", "belt", "quoin", "poly", "nook", "form", "arc", "sign", "how", "room", "cuts", "tips", "sev"]  # с такой пометкой деталь не сплошная: в прорубленное видно, а обстановка только меняла бы заслон зря
const LEAST := 0.12  # квадратных метров: мельче ничего не заслоняет

static var on := true  # замер выключает и смотрит, сколько это стоило


## Включить счёт заслонов у главного вида. Карты теней смотрят своими камерами, их это не касается.
static func apply() -> void:
	Lens.view().use_occlusion_culling = on


const NEAR := 0.16  # видеочип режет картинку в пяти сантиметрах от глаз, у края экрана - вдвое дальше
static var _probe: PhysicsShapeQueryParameters3D


## Глаз вплотную к стене или в ней самой: лист посередине закрыл бы то, что сквозь срезанную стену видно. На это время заслонов нет.
static func watch(eye: Vector3) -> void:
	if not on or G.player == null:
		return
	if _probe == null:
		_probe = PhysicsShapeQueryParameters3D.new()
		_probe.shape = SphereShape3D.new()
		(_probe.shape as SphereShape3D).radius = NEAR
		_probe.collision_mask = G.LAYER_BUILD | G.LAYER_TERRAIN
	_probe.transform.origin = eye
	var clear := G.player.get_world_3d().direct_space_state.intersect_shape(_probe, 1).is_empty()
	if Lens.view().use_occlusion_culling != clear:
		Lens.view().use_occlusion_culling = clear


static func fits(item: String, size: Vector3, data: Dictionary) -> bool:
	if not KINDS.has(item):
		return false
	var least := minf(size.x, minf(size.y, size.z))
	var most := maxf(size.x, maxf(size.y, size.z))
	if most * (size.x + size.y + size.z - least - most) < LEAST:
		return false
	for k in SOFT:
		if data.has(k):
			return false
	return true


## Числа одной детали: оси с размерами и середина, как у MultiMesh.
static func pack(xf: Transform3D, size: Vector3) -> PackedFloat32Array:
	var b := xf.basis * Basis.from_scale(size)
	var o := xf.origin
	return PackedFloat32Array([b.x.x, b.y.x, b.z.x, o.x, b.x.y, b.y.y, b.z.y, o.y, b.x.z, b.y.z, b.z.z, o.z])


## Из каких листов складывается заслон: [точки, тройки]. Лист - по двум большим осям, у бревна и бруса - два накрест.
static func leaves(f: PackedFloat32Array) -> Array:
	var v := PackedVector3Array()
	var idx := PackedInt32Array()
	for i in range(0, f.size(), 12):
		var axes: Array[Vector3] = [Vector3(f[i], f[i + 4], f[i + 8]) * 0.5, Vector3(f[i + 1], f[i + 5], f[i + 9]) * 0.5, Vector3(f[i + 2], f[i + 6], f[i + 10]) * 0.5]
		axes.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.length_squared() > b.length_squared())
		var o := Vector3(f[i + 3], f[i + 7], f[i + 11])
		for across: Vector3 in [axes[1], axes[2]] if axes[1].length_squared() < axes[2].length_squared() * 2.4 else [axes[1]]:
			var at := v.size()
			v.append_array([o - axes[0] - across, o + axes[0] - across, o + axes[0] + across, o - axes[0] + across])
			idx.append_array([at, at + 1, at + 2, at, at + 2, at + 3])
	return [v, idx]


## Заслон целого дома по его чертежу: [вид детали, место, размер, пометки].
static func of(list: Array) -> Array:
	var f := PackedFloat32Array()
	for q: Array in list:
		if fits(q[0], q[2], q[3]) or q[0] == "door" and solid(q[3]):
			f.append_array(pack(q[1], q[2]))
	return leaves(f)


## Дверь на модели дома - глухой короб. У настоящей между досками щели, и улица в них видна: она не заслон.
static func solid(door: Dictionary) -> bool:
	return str(door.get("style", "")) != "glass"


const SINK := 0.2  # на столько заслон земли глубже неё самой: прореженная сетка нигде не вылезет наружу
const FIRM := 0.04  # насколько в глубине породы обязан быть каждый угол листа и его середина

## Земля одного куска: с поверхности не видно пещер, а из пещеры - города. a - ответ ядра, у каждого вида земли берём самую редкую сетку,
## org - где кусок. Под дёрном над подкопом, у кромки ямы и в тонком своде лист, опущенный с одной стороны, вышел бы с другой и закрыл бы
## стены: поэтому про каждый спрашиваем ядро, порода ли вокруг, и всё, что задевает воздух, не берём.
static func land(w: BuiltoWorld, org: Vector3, a: Array) -> Array:
	return w.land_cover(org, a, SINK, FIRM)


static var _pool: Array[ArrayOccluder3D] = []
static var _last := 0  # с какого в прошлый раз искали
static var _idle := 0  # сколько ссылок у заслона, который висит только в запасе: одна наша и сколько держит сам вопрос


## Заслон из запаса: отслужившие не отпускаем, а берём снова. Список заслонов в движке без замка: новый в него вписывает главный поток,
## а старый вычёркивает поток отрисовки, и два разом делили бы одно место, а счёт свободных сбивался бы до падения при выходе из мира.
static func form(a: Array) -> ArrayOccluder3D:
	if (a[0] as PackedVector3Array).is_empty():
		return null
	var o: ArrayOccluder3D = null
	for i in _pool.size():
		var k := (_last + i) % _pool.size()
		if _uses(k) == _idle:
			_last = k + 1
			o = _pool[k]
			break
	if o == null:
		_grow()
		if _pool.size() == 1:
			_idle = _uses(0)
		o = _pool[-1]
	var v: PackedVector3Array = a[0]
	if v.size() % 4 == 3:
		v.append(v[0])  # движок читает на 4 байта дальше списка: с лишней точкой это место ещё наше, а у большого заслона дальше чужая страница
	o.set_arrays(v, a[1])
	return o


## Отдельной функцией: пока она не вышла, новый заслон держит и её черновая ячейка, и счёт ссылок вышел бы больше.
static func _grow() -> void:
	_pool.append(ArrayOccluder3D.new())


static func _uses(k: int) -> int:
	return _pool[k].get_reference_count()


static func hang(parent: Node, o: Occluder3D, at := Transform3D()) -> OccluderInstance3D:
	var n := OccluderInstance3D.new()
	n.occluder = o
	n.transform = at
	parent.add_child(n)
	return n
