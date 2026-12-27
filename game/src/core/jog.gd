class_name Jog
extends Node
## Игрок бежит сам, туда и обратно: замерам. На бегу в кадр приходится то, чего стоя нет вовсе: новая земля, трава, дома на месте моделей.
## Дорогу выбирает по земле - самую длинную сухую и ровную, - мелкие преграды обходит. Кончил - игрок там же, где был, и так же бодр.

const LEG := 10.0  # с в одну сторону
const STRIDE := 4.0  # м между проверками дороги
const FAR := 14  # столько проверок вперёд

var _from := Vector3.ZERO
var _look := Vector2.ZERO
var _spent := 0.0
var _way := 0.0  # куда бежит, рад
var _yaw := 0.0
var _t := 0.0
var _feel := 0.0


static func can() -> bool:
	var p := G.player
	return p != null and p.active and not p.dead and p.vehicle == null and p.deck == null and p.mount == null and not p.in_water and p.rest == "" and p.deep < 2.0


static func start() -> Jog:
	var j := Jog.new()
	G.game.add_child(j)
	return j


func _ready() -> void:
	process_priority = 50  # после джойстика, он пишет своё каждый кадр
	process_physics_priority = -1000  # и перед самим игроком
	var p := G.player
	_from = p.global_position
	_look = Vector2(p.yaw, p.pitch)
	_spent = p.energy
	p.pitch = -0.05
	var most := -1.0
	for i in 24:
		var a := i * TAU / 24.0
		var d := _clear(_from, a)
		if d > most:
			most = d
			_way = a
	_yaw = _way


static func _dir(a: float) -> Vector3:
	return Vector3(-sin(a), 0, -cos(a))


## На сколько метров вперёд отсюда путь свободен.
func _clear(from: Vector3, a: float) -> float:
	var at := from
	for i in FAR:
		var to := at + _dir(a) * STRIDE
		to.y = G.world.surface(to.x, to.z, at.y + 3.0)
		if G.world.water_level(to.x, to.z) > to.y or absf(to.y - at.y) > STRIDE * 0.55 or _shut(at, to):
			return i * STRIDE
		at = to
	return FAR * STRIDE


static func _shut(a: Vector3, b: Vector3) -> bool:
	return not G.ray(a + Vector3(0, 0.9, 0), b + Vector3(0, 0.9, 0), G.SOLID | G.LAYER_WARD, [G.player.get_rid()]).is_empty()


func _physics_process(dt: float) -> void:
	var p := G.player
	_t += dt
	var want := _way
	if fmod(_t, LEG * 2.0) >= LEG:
		var home := (_from - p.global_position) * Vector3(1, 0, 1)
		want = atan2(-home.x, -home.z) if home.length() > 3.0 else _way + PI
	_feel -= dt
	if _feel <= 0.0:
		_feel = 0.15
		_yaw = want
		for a: float in [0.0, 0.4, -0.4, 0.8, -0.8, 1.2, -1.2, 1.7, -1.7]:
			var to := p.global_position + _dir(want + a) * 3.0
			to.y = maxf(G.world.surface(to.x, to.z, p.global_position.y + 2.0), p.global_position.y - 1.0)
			if G.world.water_level(to.x, to.z) < to.y + 0.3 and not _shut(p.global_position, to):
				_yaw = want + a
				break
	p.yaw = lerp_angle(p.yaw, _yaw, 1.0 - exp(-dt * 7.0))
	p.energy = maxf(p.energy, 50.0)
	_push()


func _process(_dt: float) -> void:
	_push()


func _push() -> void:
	G.player.stick = Vector2(0, -1)
	G.player.want_run = true


func stop() -> void:
	set_process(false)
	set_physics_process(false)
	queue_free()
	var p := G.player
	p.stick = Vector2.ZERO
	p.want_run = false
	p.velocity = Vector3.ZERO
	p.global_position = _from
	p.reset_physics_interpolation()
	p.yaw = _look.x
	p.pitch = _look.y
	p.energy = _spent
