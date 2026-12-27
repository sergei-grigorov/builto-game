class_name Goad
extends RefCounted
## Под стражей игрока не тащат и не переносят: он идёт сам, куда велено. Стоит или сворачивает - окрикнут, потом ещё раз, потом
## ударят, а ушёл далеко - это уже побег. Одно правило на всех, кто водит: острог, губа, конвой. Здесь же метка места с расстоянием.

const PATIENCE: Array[float] = [10.0, 8.0, 6.0]  # до окрика, до последнего слова, до удара; дальше бьют с той же частотой
const LOST := 60.0  # дальше этого от конвоира - побег
const HIT := 7.0
const LEAST := 15.0  # ниже этого здоровье не выбивают: конвой не убивает

var nag := 0  # сколько раз уже окликнули или ударили
var blows := 0
var still := 0.0  # сколько не слушается
var _was := -1.0
var _from := 0.0
var _gone := 0.0
var _t := 0.0
var _at := Vector3.ZERO
var _round := 0.0  # сколько уже идёт в обход
var _mark: Node3D = null


func reset() -> void:
	nag = 0
	still = 0.0
	_was = -1.0
	_gone = 0.0
	_t = 0.0
	_at = G.player.global_position
	_round = 0.0


## Кадр под конвоем: to - куда велено идти, who - кто ведёт. Пусто - идёт, "call" - окрик, "last" - последнее слово, "hit" - пора
## ударить, "run" - сбежал.
func push(to: Vector3, who: Node3D, dt: float, wait: Array = PATIENCE) -> String:
	var p := G.player.global_position
	var d := G.flat(p - to).length()
	if _was < 0.0:
		_was = d
		_from = d
	if who and G.flat(p - who.global_position).length() > LOST or d > _from + LOST:
		return "run"
	_t += dt
	if _t < 1.0:
		return ""
	var step := (_was - d) / _t
	var s := _t
	_was = d
	_t = 0.0
	if step > 0.5:
		_gone += step * s
		if _gone > 6.0:
			nag = 0  # пошёл - прежнее забыто
	# Дом или забор на прямой: в обход идут боком, а то и прочь, и это не ослушание.
	var went := G.flat(p - _at).length() / s
	_at = p
	if step <= 0.5 and went > 0.8 and not G.ray(p + Vector3(0, 1.0, 0), to + Vector3(0, 1.0, 0), G.LAYER_BUILD).is_empty():
		_round += s
		if _round < 25.0:
			return ""
	elif step > 0.5:
		_round = maxf(0.0, _round - s)
	return nudge(step > 0.5, s * (2.5 if step < -0.8 else 1.0), wait)


## То же для любого дела: good - делает, что велено.
func nudge(good: bool, dt: float, wait: Array) -> String:
	still = 0.0 if good else still + dt
	if still < float(wait[mini(nag, wait.size() - 1)]):
		return ""
	still = 0.0
	_gone = 0.0
	nag += 1
	return "hit" if nag >= wait.size() else "call" if nag == 1 else "last"


## Тычок от того, кто рядом: больно, но не до смерти. false - не дотянулся.
func strike(q: Person, why: String, dmg := HIT) -> bool:
	var p := G.player
	if q == null or not is_instance_valid(q) or q.global_position.distance_to(p.global_position) > 2.6:
		return false
	blows += 1
	q._work = 0.0
	G.snd.any("thud", 1, p.global_position)
	p.shake(0.5)
	p.velocity += ((p.global_position - q.global_position) * Vector3(1, 0, 1)).normalized() * 2.4
	if p.health > LEAST + dmg:
		p.hurt(dmg, why)
	return true


# --- метка


## Показать, куда идти: кольцо на земле, стрелка над ним и сколько ещё метров. INF - убрать.
func point(to: Vector3, dt: float) -> void:
	if to == Vector3.INF:
		if is_instance_valid(_mark):
			_mark.queue_free()
		_mark = null
		return
	if not is_instance_valid(_mark):
		_mark = _made()
		G.folk.add_child(_mark)
	_mark.global_position = to + Vector3(0, 0.05, 0)
	var c := _mark.get_node("cone") as Node3D
	c.position.y = 2.35 + sin(Time.get_ticks_msec() * 0.004) * 0.10
	c.rotate_y(dt * 1.5)
	var l := _mark.get_node("far") as Label3D
	var d := G.flat(G.player.global_position - to).length()
	l.visible = d > 3.0
	l.text = Lang.t("%d м") % roundi(d)


static func _made() -> Node3D:
	var out := Node3D.new()
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(1.0, 0.78, 0.30, 0.85)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.no_depth_test = true
	var ring := MeshInstance3D.new()
	var t := TorusMesh.new()
	t.inner_radius = 0.42
	t.outer_radius = 0.48
	t.rings = 28
	t.ring_segments = 6
	ring.mesh = t
	var cone := MeshInstance3D.new()
	var k := CylinderMesh.new()
	k.top_radius = 0.13
	k.bottom_radius = 0.0
	k.height = 0.26
	k.radial_segments = 4
	cone.mesh = k
	cone.name = "cone"
	for n: MeshInstance3D in [ring, cone]:
		n.material_override = m
		Shade.cast(n, false)
		out.add_child(n)
	var l := label(40)
	l.name = "far"
	l.position.y = 2.85
	out.add_child(l)
	out.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	return out


## Надпись в мире, видная сквозь всё и одного размера издали.
static func label(size: int, col := Color(1.0, 0.86, 0.52)) -> Label3D:
	var l := Label3D.new()
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.fixed_size = true
	l.pixel_size = 0.0011
	l.font = Kit.font()
	l.font_size = size
	l.outline_size = 12
	l.modulate = col
	l.outline_modulate = Color(0.24, 0.15, 0.08, 0.9)
	return l
