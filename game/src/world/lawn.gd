class_name Lawn
extends RefCounted
## Карта дёрна вокруг игрока: где кончается трава, с шагом 25 см. По ней шейдер земли рисует дёрн круглой подушкой выше дороги.
## Там же доля песка: стык песка с землёй идёт по краям комьев, см. clods.gdshaderinc.
## Картинка 128 x 128 м замкнута сама на себя: плитка мира (x, z) лежит в клетке (x mod 8, z mod 8).

const SIDE := 8  # плиток на сторону
const REACH := 3  # плиток вокруг игрока

var _pic: Image
var _tex: ImageTexture
var _have := {}
var _dirty := false
var _soon := false  # плитка у самых ног: ждать нельзя
var _wait := 0  # кадров до следующей отправки: на каждой границе плиток приходит семь, и каждая гнала в видеопамять весь мегабайт
var _held: Array[Callable] = []  # ждёт, пока сменится сама земля


func _init() -> void:
	var n := SIDE * 64
	_pic = Image.create(n, n, false, Image.FORMAT_RGBA8)
	_tex = ImageTexture.create_from_image(_pic)
	for m: String in ["edge", "edge:fine", "terrain", "terrain:fine", "bare", "bare:fine"]:
		G.mat(m).set_shader_parameter("lawn_map", _tex)


func around(c: Vector2i) -> void:
	for k: Vector2i in _have.keys():
		if maxi(absi(k.x - c.x), absi(k.y - c.y)) > REACH:
			_have.erase(k)
	for r in REACH + 1:
		for dx in range(-r, r + 1):
			for dz in range(-r, r + 1):
				var k := Vector2i(c.x + dx, c.y + dz)
				if maxi(absi(dx), absi(dz)) == r and not _have.has(k):
					ask(k)


## Земля или дорога на плитке изменилась.
func ask(k: Vector2i) -> void:
	_have[k] = int(_have.get(k, 0)) + 1
	if _busy.has(k):
		return  # прежнюю ещё считают: устареет - спросим заново, см. _got
	_busy[k] = true
	var ver: int = _have[k]
	var w := G.world
	G.job(func() -> void:
		var b := w.lawn(k.x, k.y)
		_got.call_deferred(k, ver, b), false, Vector3((k.x + 0.5) * 16.0, 0, (k.y + 0.5) * 16.0))


var _busy: Dictionary = {}  # плитки, которые считают


func _got(k: Vector2i, ver: int, b: PackedByteArray) -> void:
	var since := Laps.open()
	_take(k, ver, b)
	Laps.shut(&"сдача: трава", since)


func _take(k: Vector2i, ver: int, b: PackedByteArray) -> void:
	_busy.erase(k)
	if G.world != null and _have.get(k, ver) != ver:
		_have[k] = int(_have[k]) - 1  # ask прибавит
		ask(k)
	else:
		_done(k, ver, b)


## Проложили дорогу или срыли её. Плитку, которую ядро как раз считает, спрашиваем заново: в ней ещё старая трава.
func redo(box: AABB) -> void:
	var b := box.grow(2.0)
	for x in range(floori(b.position.x / 16.0), floori(b.end.x / 16.0) + 1):
		for z in range(floori(b.position.z / 16.0), floori(b.end.z / 16.0) + 1):
			if _have.has(Vector2i(x, z)):
				ask(Vector2i(x, z))


func has(k: Vector2i) -> bool:
	return _have.has(k)


func _done(k: Vector2i, ver: int, b: PackedByteArray) -> void:
	if G.world == null or _have.get(k, -1) != ver or b.size() != 16384:
		return
	if G.terrain.digging(k):
		_held.append(_done.bind(k, ver, b))
		return
	_pic.blit_rect(Image.create_from_data(64, 64, false, Image.FORMAT_RGBA8, b), Rect2i(0, 0, 64, 64), Vector2i(posmod(k.x, SIDE), posmod(k.y, SIDE)) * 64)
	_dirty = true
	var p := G.player.global_position if G.player else Vector3.ZERO
	_soon = _soon or G.player == null or not G.player.active or maxi(absi(k.x - floori(p.x / 16.0)), absi(k.y - floori(p.z / 16.0))) < 2


## Раз за кадр: всё пришедшее уходит в видеопамять одной отправкой.
func flush() -> void:
	var held := _held
	_held = []
	for f: Callable in held:
		f.call()
	_wait -= 1
	if _dirty and (_soon or _wait <= 0):
		_soon = false
		_wait = 12
		_dirty = false
		_tex.update(_pic.duplicate())  # отдельный поток отрисовки прочтёт её позже, а мы ещё будем в ней рисовать
