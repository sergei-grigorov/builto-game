class_name Creature
extends CharacterBody3D
## Один зверь: пасётся, пугается, охотится, приручается, а после охоты с него снимают шкуру и мясо.

var kind := "deer"
var d: Dictionary
var hp := 50.0
var dead := false
var tame := false
var own := ""  # чья скотина: деревня. Пусто - ничья или игрока
var trust := 0.0
var grown := 1.0
var rider := false
var saddled := false
var yoke: Vehicle = null  # повозка, в которую запряжён
var milk_day := -9
var wool_day := -9
var love := -9
var skinned := false
var meat_left := 0
var state := "idle"
var _t := 0.0
var _goal := Vector3.ZERO
var _foe: Node3D = null
var _body: Node3D
var _sk: Limbs
var _graze := 0.0
var _alarm := 0.0
var _walk := 0.0
var _yaw := 0.0
var _bite := 0.0
var _fear := Vector3.ZERO
var _stuck := 0.0
var _rot := 0.0
var _call := 5.0
var _odd := false
var _ride := Vector2.ZERO
var _ride_yaw := 0.0
var _ride_run := false
var _ride_jump := false
var _eggs := 0.0
var _bleed := 0.0  # сколько здоровья ещё вытечет из ран
var _drops := 0.0  # метров до следующей капли на земле
var _flinch := 0.0  # вздрогнул от удара: 1 - только что
var _marks: Array[Node3D] = []
var _sink := 0.0
var wind := 1.0  # дыхание: 1 - свеж, 0 - выдохся
var blown := false  # загнан: пока не отдышится, рывка не будет
var _puff := 0.0  # тяжело дышит: голова ниже, бока ходят
var _zig := 0.0
var _away := Vector3.ZERO  # куда бежал бы по прямой
var _chase := 0.0  # секунд погони без удара
var _gap := 0.0  # с какого расстояния погнался
var _bar := false  # до добычи не добраться: вода, стена или она наверху
var _bar_t := 0.0
var _sulk := 0.0  # бросил погоню и ещё не отошёл
var _rear := 0.0  # встал на дыбы, пугает


## Съеденная или разделанная туша исчезает сама: из общего списка её убирают тут же, пока по нему не прошёлся охотник.
func _exit_tree() -> void:
	if G.fauna and is_instance_valid(G.fauna):
		G.fauna.list.erase(self)


func setup(k: String) -> void:
	kind = k
	d = Species.ALL[k]
	hp = d.hp
	meat_left = int(d.get("meat", 0)) + int(d.get("poultry", 0))
	collision_layer = G.LAYER_BODY
	collision_mask = G.SOLID
	floor_max_angle = deg_to_rad(55)
	floor_snap_length = 0.4
	platform_floor_layers = 0
	var m: Dictionary = G.meta.animals[k]
	var cs := CollisionShape3D.new()
	var sp := CapsuleShape3D.new()
	sp.radius = d.rad
	sp.height = maxf(sp.radius * 2.02, float(m.h) + float(d.rad) * 0.9)
	cs.shape = sp
	cs.position.y = sp.height * 0.5
	add_child(cs)
	_body = Node3D.new()
	add_child(_body)
	Laps.made(&"зверь")
	_sk = Limbs.new()
	_body.add_child(_sk)
	_sk.setup("a_" + k, G.meta.beast, G.meta.beast_parent, "solid:skin")
	_yaw = G.rng.randf() * TAU
	_t = G.rng.randf_range(1.0, 5.0)


func height() -> float:
	return float(G.meta.animals[kind].h) * _body.scale.y


func length() -> float:
	return float(G.meta.animals[kind].len)


## Проходит ли отрезок через тело: зверь длиннее своей капсулы.
func crossed(a: Vector3, b: Vector3) -> bool:
	var f := Vector3(-sin(_yaw), 0, -cos(_yaw)) * length() * 0.5
	var c := global_position + Vector3(0, height() * (1.05 if not dead else 0.3), 0)
	var q := Geometry3D.get_closest_points_between_segments(a, b, c - f, c + f)
	return q[0].distance_to(q[1]) < float(d.rad) * 1.15


var _laid := false
var _form: Array = []
var _form_key := 0


## Видимая туша: [[грани, где она], ...]. Лежит она не там, где столбик столкновений, поэтому взгляд ищет её по самим граням.
## Пока падает, граней нет: годится и тело для столкновений.
func look() -> Array:
	if _lain < 1.5:
		return []  # поза ещё складывается: грани, снятые раньше, так и остались бы не там, где туша
	var key := hash([skinned, meat_left])
	if key != _form_key:
		var far: Array = []
		if meat_left > 0 or not skinned:
			far = Limbs.known(G.people(_sk._name + "_far"))
			var fine := Limbs.known(_sk.fine())
			if far.is_empty() or fine.is_empty():
				return []  # точки тела ещё спрашивают: пока годится и тело для столкновений
		var bones := _sk.get_node_or_null("Bones") as MeshInstance3D
		var bare := Sight.faces(bones.mesh) if bones else []
		if bones and bare.is_empty():
			return []  # и кости тоже: запомни их пустыми - остов так и пропускал бы взгляд в землю
		_form_key = key
		_form = []
		if not far.is_empty():
			_form.append([Sight.shell(Limbs.cast(far, _sk.stance())), _sk])
			_finer(key)
		if bones:
			_form.append([bare, bones])
	return _form.map(func(q: Array) -> Array: return [q[0], (q[1] as Node3D).global_transform])


## Простое тело тоньше того, что игрок видит вблизи: уши, копыта и край спины торчали за него, и взгляд туда попадал в землю. Подробные
## грани лепит рабочий поток, а до тех пор служат простые.
func _finer(key: int) -> void:
	var all := Limbs.known(_sk.fine())
	var to := _sk.stance()
	var id := get_instance_id()
	G.job(func() -> void:
		var got := Sight.shell(Limbs.cast(all, to))
		(func() -> void:
			var c := instance_from_id(id) as Creature
			if c and c._form_key == key and not got.is_empty():
				c._form[0][0] = got).call_deferred(), true, Vector3.INF, false)


## Где голова: туда бьют сильнее.
func head() -> Vector3:
	var b: int = _sk._idx["head"]
	return _sk.global_transform * _sk.get_bone_global_pose(b).origin


## Попал ли взмах: в тело или в голову. Возвращает, на каком метре отрезка, и -1, если мимо.
func struck(a: Vector3, b: Vector3) -> float:
	var h := head()
	var q := Geometry3D.get_closest_point_to_segment(h, a, b)
	if q.distance_to(h) < float(d.rad) * 0.62 + 0.05:
		return q.distance_to(a)
	return (Geometry3D.get_closest_point_to_segment(global_position + Vector3(0, height() * 1.05, 0), a, b)).distance_to(a) if crossed(a, b) else -1.0


## Удар пришёлся в голову или в шею.
func at_head(a: Vector3, b: Vector3) -> bool:
	var h := head()
	return Geometry3D.get_closest_point_to_segment(h, a, b).distance_to(h) < float(d.rad) * 0.62 + 0.05


## Как быстро бежит сейчас: рывок короткий, выдохшийся еле трусит.
func pace() -> float:
	return lerpf(d.tired, d.r, smoothstep(0.0, 0.3, wind)) if d.has("burst") else float(d.r)


## Дыхание тает на бегу и возвращается, когда стоишь. Раненый выдыхается быстрее.
func _breathe(sp: float, dt: float) -> void:
	if not d.has("burst"):
		return
	if sp > float(d.w) * 1.7:
		wind = maxf(0.0, wind - dt / float(d.burst) * (1.0 + (1.0 - limp()) * 2.5))
		blown = blown or wind <= 0.0
	else:
		wind = minf(1.0, wind + dt / (float(d.burst) * (4.0 if sp <= 0.0 else 7.0)))
		blown = blown and wind < 0.55
	_puff = move_toward(_puff, 1.0 if blown and sp <= 0.0 else 0.0, dt * 1.6)
	if blown and float(d.rad) > 0.28:
		_zig -= dt
		if _zig < 0.0:
			_zig = G.rng.randf_range(1.5, 2.2)
			G.snd.at("snort", global_position + Vector3(0, 0.6, 0), -15.0, -0.22 if float(d.rad) > 0.5 else 0.05)


## Во сколько раз раненый медленнее. Хищник терпит дольше.
func limp() -> float:
	var k := smoothstep(0.0, 0.9, hp / float(d.hp))
	return lerpf(0.78 if d.mood == "wild" else 0.48, 1.0, k)


func title() -> String:
	var n: String = d.n
	if tame:
		n += Lang.t(", ручная") if n.ends_with(Lang.t("а")) or n.ends_with(Lang.t("ь")) and kind == "horse" else Lang.t(", ручной")
	return n


func saddle() -> Vector3:
	return get_global_transform_interpolated().origin + Vector3(0, height() - 0.55 + float(G.meta.animals[kind].h) * 0.35, 0)


## Если зверя засыпало или он провалился - наверх. Отдаёт место, куда выбираться, INF - всё в порядке. Выбираются шагом, а не скачком.
static func _unstick(b: CharacterBody3D) -> Vector3:
	if Engine.get_physics_frames() / 3 % 7 != b.get_instance_id() % 7:  # тройками шагов: живут и через два на третий
		return Vector3.INF
	var p := b.global_position + Vector3(0, 0.5, 0)
	if G.world.density(p) > 0.25:
		var up := G.world.surface(p.x, p.z, p.y + 6.0) + 0.1
		if up - b.global_position.y > 1.2:
			# Упёрся в стенку ямы: отступает от неё, а не взлетает наверх.
			for r: float in [0.5, 0.9, 1.4]:
				for i in 8:
					var o := p + Vector3(cos(i * TAU / 8.0), 0, sin(i * TAU / 8.0)) * r
					if G.world.density(o) < 0.1 and G.world.density(o + Vector3(0, 0.9, 0)) < 0.1:
						return Vector3(o.x, G.world.surface(o.x, o.z, p.y + 0.3) + 0.05, o.z)
		return Vector3(p.x, up, p.z)
	return Vector3.INF


# --- разум


const FAR_OFF := 22.0  # дальше зверь идёт без столкновений и думает через два шага на третий

const LAZY := 45.0  # дальше этого ноги переставляет вдвое реже: оттуда не разобрать
const SPARE := 3  # через сколько шагов живёт тот, кого не видно и с кем ничего не происходит

var _acc := randf() * 0.05
var _lived := -1  # в каком кадре жил
var _coast := Vector3.ZERO  # между своими шагами едет с той же скоростью, чтобы движение было ровным
var _ahead := 0.0  # сколько времени уже проехал так
var _span := STEP  # сколько из нынешнего шага осталось пройти
var _ran := 0.0  # сколько метров уже проехал
var _free := Vector3.INF  # куда выбирается из земли
var _gait := -1.0  # с какой скоростью переставляет ноги между своими шагами
var _posed := -1  # в каком кадре вставал в позу
var _posed_step := 0
var _rest := 0.0  # когда снова проверить опору под стоящим
var _turn_t := 0.0
var _shut := false  # закрыт холмом, домом или стеной
var _shut_t := 0.0
var _lain := 0.0


## Пора ли жить: acc - сколько накопилось, was - в каком кадре жил, every - через сколько шагов. Кадр долгий, и шагов физики в нём
## два-три - живёт раз в кадр: увидеть остальные нельзя, а каждый удлиняет следующий кадр.
static func due(acc: float, was: int, every: int) -> bool:
	var fresh := was != Engine.get_process_frames() or acc > 3.0 * STEP - 0.004
	if every > 1:
		return fresh and acc > every * STEP - 0.004
	return fresh


const STEP := 1.0 / 60.0

var _spin := 0.0  # на сколько доворачивается за шаг физики
var _quiet := 0.0  # столько времени с прошлого решения можно не выяснять, не пора ли решать
var _idling := false  # и это потому, что он ничем не занят
var _off := false  # дальше FAR_OFF


## Не случилось ли за это время срочного: такое не ждёт, см. _often.
func _still_quiet() -> bool:
	if dead or rider or yoke or state in ["hunt", "flee"] or _free != Vector3.INF or _coast == Vector3.ZERO and velocity.length_squared() > 0.04:
		return false
	return not _idling or state in ["idle", "walk"] and _bleed <= 0.0 and not _afloat and not (tame and _off)


## Через сколько шагов физики решать, что делать. Погоня, бегство, падение и плавание не ждут.
func _often() -> int:
	if dead:
		return 2 if unseen(self) else 1
	if state in ["hunt", "flee"] or _free != Vector3.INF or _coast == Vector3.ZERO and velocity.length_squared() > 0.04:
		return 1
	var far := global_position.distance_squared_to(G.player.global_position)
	if far > 64.0 and state == "idle" and _rear <= 0.0 and _bleed <= 0.0 and not _afloat and is_on_floor() and velocity.length_squared() < 0.01:
		return 6  # стоит и щиплет траву: думает десять раз в секунду, а ноги, шея и хвост живут в позе
	return 2 if far < 64.0 and not unseen(self) else 3


func _face() -> void:
	var n := _often()
	_quiet = n * STEP - 0.004
	_idling = n > 3
	_spin = absf(angle_difference(rotation.y, _yaw)) / n if n > 1 else 0.0
	rotation.y = rotate_toward(rotation.y, _yaw, _spin) if n > 1 else _yaw


## Ход со столкновениями за время dt, а не за один шаг физики.
## Рядом могла вырасти куча груза или встать стена, и он оказался внутри: движок вытолкнул бы его наружу одним рывком. Наружу он
## выходит шагом, за несколько шагов физики. А борт идущего судна, телега, бревно или створка двигают его как есть: придержи его, и он
## остался бы внутри. Отдаёт, толкнуло ли его такое.
static func slide(n: CharacterBody3D, dt: float) -> bool:
	var k := maxf(1.0, dt / n.get_physics_process_delta_time())  # при ускоренном времени шаг физики и сам длиннее
	var was := n.global_position
	var most := maxf(Vector2(n.velocity.x, n.velocity.z).length(), 2.0) * dt * 1.2 + 0.01
	n.velocity *= k
	n.move_and_slide()
	n.velocity /= k
	var d := (n.global_position - was) * Vector3(1, 0, 1)
	# Сдвинулся не дальше, чем шёл сам: никто его не толкал, и чего он коснулся, можно не спрашивать.
	if d.length_squared() <= pow(Vector2(n.velocity.x, n.velocity.z).length() * dt + 0.005, 2.0):
		return false
	for i in n.get_slide_collision_count():
		var c := n.get_slide_collision(i)
		for j in c.get_collision_count():
			if _mobile(c.get_collider(j)) and (c.get_collider_velocity(j).length_squared() > 0.04 or not c.get_collider(j) is RigidBody3D or (c.get_collider(j) as RigidBody3D).linear_velocity.length_squared() > 0.04):
				return true
	if d.length() > most:
		var to := was + d.normalized() * most
		n.global_position = Vector3(to.x, n.global_position.y, to.z)
	return false


static var _probe: PhysicsTestMotionParameters3D = null


## Ход по ровному полу вместо slide. Тот каждый раз роняет тело на пол и делением пополам ищет, где оно коснулось, а на ровном это известно
## и так. Здесь одна проба всем телом вдоль пола, чуть выше него, и луч вниз. tilt - наклон пола под ногами. Отдаёт наклон там, куда
## пришёл. Задел хоть что-то, пол ушёл, поднялся на ступень или едет сам - ZERO: ничего не сдвинуто, и ход делает тело, как всегда.
static func level(n: CharacterBody3D, tilt: Vector3, dt: float) -> Vector3:
	if tilt.y <= 0.985:
		return Vector3.ZERO
	var v := n.velocity
	var by := Vector3(v.x, -(tilt.x * v.x + tilt.z * v.z) / tilt.y, v.z) * dt
	if _probe == null:
		_probe = PhysicsTestMotionParameters3D.new()
		_probe.recovery_as_collision = true
		_probe.max_collisions = 1
	var from := n.global_transform
	from.origin.y += 0.03
	_probe.from = from
	_probe.motion = by
	_probe.margin = n.safe_margin
	if PhysicsServer3D.body_test_motion(n.get_rid(), _probe):
		return Vector3.ZERO
	var p := n.global_position + by
	var h := G.ray(p + Vector3(0, 0.5, 0), p - Vector3(0, 0.25, 0), n.collision_mask)
	if h.is_empty() or (h.normal as Vector3).y <= 0.985 or absf((h.position as Vector3).y - p.y) > 0.04 or _mobile(h.collider):
		return Vector3.ZERO
	n.velocity.y = 0.0
	p.y = (h.position as Vector3).y + clampf(p.y - (h.position as Vector3).y, 0.0, 0.01)
	n.global_position = p
	return h.normal


## Может ли это двигаться само: судно, телега, катящееся бревно, механизм, дверь и ворота. Люди друг друга не толкают, см. Person._elbow.
static func _mobile(o: Object) -> bool:
	return o != null and (o is RigidBody3D or o is AnimatableBody3D or o is StaticBody3D and (o as Node).get_parent() is Fitted)


## Ход, которым едут до следующего решения. Вверх и вниз - только по склону под ногами: в самом ходе есть ещё и прижим к полу, и
## рывок на кочку, продолжать их нельзя - человека трясло бы.
## most - как быстро он сейчас идёт сам: стена или бревно могли вытолкнуть его за этот шаг куда дальше, и по толчку продолжать ход нельзя.
## level - наклон пола, если его знают и без хода телом.
static func coast(n: CharacterBody3D, moved: Vector3, dt: float, most: float, level := Vector3.ZERO) -> Vector3:
	var v := moved / dt
	if v.x * v.x + v.z * v.z > most * most * 1.44 + 0.04:
		return Vector3.ZERO
	var up := level if level != Vector3.ZERO else n.get_floor_normal()
	return Vector3(v.x, -(up.x * v.x + up.z * v.z) / up.y if up.y > 0.5 else 0.0, v.z)


## Стоит на месте и ничего не происходит: проверять опору каждый шаг незачем, хватит нескольких раз в секунду. left - сколько до проверки.
static func rests(n: CharacterBody3D, sp: float, left: float) -> bool:
	return sp <= 0.0 and n.is_on_floor() and n.velocity.length_squared() < 0.01 and left > 0.0


## Не в кадре: за спиной или далеко сбоку. Кости можно не двигать.
static func unseen(n: Node3D) -> bool:
	if _cam_at != Engine.get_process_frames():
		_cam_at = Engine.get_process_frames()
		_cam = G.player.camera.global_transform
	var v := n.global_position + Vector3(0, 0.8, 0) - _cam.origin
	return v.length_squared() > 9.0 and v.normalized().dot(-_cam.basis.z) < 0.35


static var _cam := Transform3D()  # откуда смотрят: спрашивают об этом все и помногу раз за кадр
static var _cam_at := -1


## Подать голос. cry - громкий особый крик: ржание, вой, рёв оленя; у кого его нет, скажет обычным.
func voice(db: float, cry := false, pitch := 0.0) -> void:
	var n := str(d.get("cry", d.get("s", "")) if cry else d.get("s", ""))
	if n != "":
		G.snd.at(n, global_position + Vector3(0, 0.6, 0), db, pitch + float(d.get("tone", 0.0)) + 0.28 * (1.0 - grown))


## Дальний ход: по прямой, по верху земли, без лучей и тел. draft - осадка: по воде глубже этого плывёт, а не бредёт по дну.
const CLIMB := 1.3  # м/с по сваям и лестнице из воды


static func glide(n: CharacterBody3D, dir: Vector3, sp: float, yaw: float, dt: float, draft := 1e9) -> float:
	if sp <= 0.0:
		_settle(n, dt, draft)
		return yaw
	yaw = lerp_angle(yaw, atan2(-dir.x, -dir.z), 1.0 - exp(-dt * 6.0))
	var p := n.global_position + Vector3(-sin(yaw), 0, -cos(yaw)) * sp * dt
	p.y = G.world.surface(p.x, p.z, n.global_position.y + 2.0)
	var pave := Dockside.pave(p)
	if pave > p.y and n.global_position.y > pave - Dockside.UNDER:
		p.y = pave  # набережная и пирс - не дно под ними
	if p.y > n.global_position.y + 0.7:
		# Крутой уступ: сперва забирается, потом идёт дальше.
		n.rotation.y = yaw
		var wet := G.water.level(n.global_position)
		n.global_position.y += minf((CLIMB if wet > -900.0 and wet > G.world.top(n.global_position.x, n.global_position.z) + 0.6 else 4.0) * dt, p.y - n.global_position.y)
		n.velocity = Vector3.ZERO
		return yaw
	var bed := p.y
	if p.y < n.global_position.y - 0.6:
		p.y = maxf(p.y, n.global_position.y - 6.0 * dt)  # с уступа сходит, а не проваливается
	var l := G.water.level(p)
	# И где уже мелко, а он выше дна: идёт по доскам, и у того берега они не кончаются, иначе брёл под мостом.
	if l > -900.0 and (l - bed > draft or bed < l and n.global_position.y > bed + 0.45):
		# Мост ищут по глубине под ним, а не по тому, насколько уже провалился: иначе сходил с досок вниз и всплывал посреди реки.
		var dry := n.global_position.y > l - 0.3
		var deck := G.ray(Vector3(p.x, minf(l + 3.0, n.global_position.y + 1.0) if dry else l + 3.0, p.z), Vector3(p.x, l - 0.5, p.z), G.LAYER_BUILD)
		var top := (deck.position as Vector3).y if not deck.is_empty() else -INF
		if top > n.global_position.y + 0.7:
			# Доплыл до пирса: лезет по сваям, а не взлетает на настил.
			n.rotation.y = yaw
			n.global_position.y += CLIMB * dt
			n.velocity = Vector3.ZERO
			return yaw
		if top > -INF:
			p.y = maxf(top, n.global_position.y - 6.0 * dt)
		elif l - p.y > draft:
			p.y = move_toward(clampf(n.global_position.y, p.y, l), l - draft, 1.2 * dt)
	n.rotation.y = yaw
	n.global_position = p
	n.velocity = Vector3.ZERO
	return yaw


## Стоит на месте, а под ним глубина: волна ушла вниз - опускается за ней, а не висит над водой. На досках и на мели стоит, как стоял.
static func _settle(n: CharacterBody3D, dt: float, draft: float) -> void:
	var p := n.global_position
	var l := G.water.level(p)
	if l < -900.0 or p.y > l + 0.5 or l - p.y > draft or l - G.world.surface(p.x, p.z, p.y + 2.0) < draft * 1.1:
		return
	if G.ray(p + Vector3(0, 0.6, 0), p - Vector3(0, 0.3, 0), G.LAYER_BUILD).is_empty():
		n.global_position.y = move_toward(p.y, l - draft * 1.05, 1.2 * dt)


## Далеко, не на глазах и ничем не занят: пасётся и бродит так же, но думает и шагает реже. Погоня, бегство, рана и вода - как всегда.
func _idles() -> bool:
	return state in ["idle", "walk"] and _bleed <= 0.0 and not _afloat and yoke == null and not tame and (_shut or unseen(self))


## Закрыт ли от глаз: макушка, грудь и круп с запасом на шаг вперёд. Спрашиваем несколько раз в секунду, закрытого - чаще.
func _look_out(dt: float, dist: float) -> void:
	_shut_t -= dt
	if _shut_t > 0.0:
		return
	_shut_t = 0.12 if _shut else 0.4
	var was := _shut
	_shut = false
	if dist > 15.0 and rider == false and yoke == null:
		var h := height() + float(d.rad)
		var f := Vector3(-sin(_yaw), 0, -cos(_yaw)) * (length() * 0.5 + 0.7)
		var p := global_position
		var pts: Array[Vector3] = [p + Vector3(0, h * 1.15, 0), p + f + Vector3(0, h * 0.9, 0), p - f + Vector3(0, h * 0.7, 0), p + Vector3(0, h * 0.4, 0)]
		_shut = Veil.hidden(G.player.camera.global_position, Veil.drift(0.25), pts)
	if was != _shut:
		_sk.shut = _shut


func _physics_process(dt: float) -> void:
	if not Laps.on:
		_each_step(dt)
		return
	var since := Laps.open()
	_each_step(dt)
	Laps.shut(&"шаг зверей", since)


func _each_step(dt: float) -> void:
	if _lived == Engine.get_process_frames() and _acc + dt <= 3.0 * STEP - 0.004 and not rider and not yoke:
		# В этом кадре уже жил: остальные его шаги физики только едет дальше, см. due.
		_acc += dt
		if _coast != Vector3.ZERO:
			global_position += _coast * dt
			_ahead += dt
		if _spin > 0.0:
			rotation.y = rotate_toward(rotation.y, _yaw, _spin)
		return
	if _acc + dt <= _quiet and _still_quiet():
		# Решать рано, и ничего срочного: идёт дальше, как решил, а ноги - своим чередом.
		_acc += dt
		if _coast != Vector3.ZERO:
			global_position += _coast * dt
			_ahead += dt
		if _spin > 0.0:
			rotation.y = rotate_toward(rotation.y, _yaw, _spin)
		if not _off and _gait >= 0.0:
			_animate(dt, _gait)
		return
	var off := global_position.distance_squared_to(G.player.global_position) > FAR_OFF * FAR_OFF and not dead and rider == false
	_off = off
	_acc += dt
	var every := (SPARE * 3 if _idles() else 3) if off else _often()
	if not rider and not yoke and not due(_acc, _lived, every):
		_quiet = every * STEP - 0.004
		_idling = every > 3
		if _coast != Vector3.ZERO:
			global_position += _coast * dt
			_ahead += dt
		if _spin > 0.0:
			rotation.y = rotate_toward(rotation.y, _yaw, _spin)
		if not off and not dead and _gait >= 0.0:
			_animate(dt, _gait)  # ноги - каждый кадр
		return
	dt = _acc
	_acc = 0.0
	_quiet = 0.0
	_span = maxf(dt - _ahead, 0.001)
	_ran = _coast.length() * _ahead
	_ahead = 0.0
	_coast = Vector3.ZERO
	_lived = Engine.get_process_frames()
	_gait = -1.0
	_spin = 0.0
	if _bleed > 0.0 and not dead and _ooze(dt):
		return
	if not G.terrain.loaded(global_position):
		velocity = Vector3.ZERO
		return
	if dead:
		_lie(dt)
		return
	_t -= dt
	if _free == Vector3.INF:
		_free = _unstick(self)
	if _free != Vector3.INF:
		velocity = Vector3.ZERO
		global_position = global_position.move_toward(_free, 100.0 if unseen(self) else 1.6 * dt)
		if global_position == _free:
			_free = Vector3.INF
		_animate(dt, 0.8)
		return
	_bite = maxf(0.0, _bite - dt)
	_call -= dt
	if _call < 0.0:
		_call = G.rng.randf_range(9.0, 26.0)
		if (d.has("s") or d.has("cry")) and (d.mood != "wild" or state == "hunt"):
			voice(-8.0, G.rng.randf() < float(d.get("rare", 0.12)))
	if grown < 1.0:
		grown = minf(1.0, grown + dt / Sky3D.DAY / 2.0)
	_body.scale = Vector3.ONE * lerpf(0.5, 1.0, grown)
	if kind == "chicken" and tame and grown >= 1.0:
		_eggs += dt / Sky3D.DAY
		if _eggs > 0.8:
			_eggs = 0.0
			G.loose.drop({"id": "egg", "n": 1}, global_position + Vector3(0, 0.2, 0), Vector3(0, 0.1, 0))
	if rider:
		_ridden(dt)
		return
	if yoke:
		_pull(dt)
		return
	_think(dt)
	var dir := Vector3.ZERO
	var sp := 0.0
	match state:
		"walk", "follow", "hunt", "flee":
			dir = (_goal - global_position) * Vector3(1, 0, 1)
			sp = d.w if state == "walk" else pace()
			if state == "follow":
				sp = d.w * 1.4 if dir.length() < 7.0 else d.r * 0.85
			if state == "flee":
				dir = _fear
			if dir.length() < 0.5:
				sp = 0.0
			if state != "walk":
				sp *= limp()
			if state == "hunt":
				if _bar:
					sp = 0.0
				elif _bite > 0.5:
					sp *= 0.6  # ударил - сбился с шага
				if sp <= 0.0 and dir.length() > 0.5:
					_yaw = lerp_angle(_yaw, atan2(-dir.x, -dir.z), 1.0 - exp(-dt * 6.0))
					rotation.y = _yaw
	_breathe(sp, dt)
	_sulk -= dt
	sp = _wade(sp, dt)
	if _afloat and sp <= 0.0 and rider == false:
		# В воде не отдыхают: к берегу.
		state = "walk"
		_t = 5.0
		_goal = global_position + _ashore(Vector3(-sin(_yaw), 0, -cos(_yaw))) * 14.0
		dir = _goal - global_position
		sp = 1.0
	if off:
		_turn_t -= dt
		if sp > 0.0 and _turn_t < 0.0:
			_turn_t = 0.5
			_way = _avoid(dir.normalized())
		_yaw = glide(self, _way, sp, _yaw, dt, draft())
		_animate(dt, sp)
	else:
		_step(dir.normalized(), sp, dt)


var _way := Vector3.FORWARD
var _way_off := 0.0
var _afloat := false
var _sea := 0.0  # 0 - на ногах, 1 - плывёт
var _wet := 0.0
var _shore := Vector3.ZERO
var _shore_t := 0.0


## Сколько тела под водой у плывущего: спина и голова над ней.
func draft() -> float:
	return (float(G.meta.animals[kind].h) + float(d.rad) * 0.9) * _body.scale.y * 0.84


## Вода: по грудь - медленнее, глубже - вплавь. Возвращает, как быстро идёт на самом деле.
func _wade(sp: float, dt: float) -> float:
	var l := G.water.level(global_position)
	_wet = l - global_position.y if l > -900.0 else 0.0
	if _wet > 0.3 and not _afloat and not G.water.covers(global_position + Vector3(0, 0.25, 0)):
		_wet = 0.0
	_afloat = _wet > draft() * (0.90 if _afloat else 1.03)
	_sea = move_toward(_sea, 1.0 if _afloat else 0.0, dt * 2.5)
	return clampf(sp * 0.55, minf(sp, 1.2), 2.3) if _afloat else sp * lerpf(1.0, 0.65, smoothstep(0.3, 1.0, _wet / draft()))


## Впереди берег или мостки, на которые можно выбраться, а не камень на дне. wet - сколько воды над подошвами плывущего.
static func bank(p: Vector3, fwd: Vector3, wet: float) -> bool:
	var l := p.y + wet
	for r: float in [0.7, 1.3]:
		var q := p + fwd * r
		if G.world.top(q.x, q.z) > l - 0.5:
			return true
	return not G.ray(Vector3(p.x, l + 0.15, p.z), Vector3(p.x, l + 0.15, p.z) + fwd * 1.1, G.LAYER_BUILD).is_empty()


## Куда плыть: к ближнему берегу, лучше к тому, что по пути.
func _ashore(dir: Vector3, deep := draft() * 0.7) -> Vector3:
	_shore_t -= 1.0
	if _shore_t > 0.0 and _shore != Vector3.ZERO:
		return _shore
	_shore_t = 12.0
	var least := 1e9
	_shore = dir
	for i in 12:
		var q := dir.rotated(Vector3.UP, i * TAU / 12.0)
		for r: float in [3.0, 6.0, 11.0, 18.0, 28.0, 42.0, 65.0]:
			var p := global_position + q * r
			if G.world.water_level(p.x, p.z) - G.world.top(p.x, p.z) < deep:
				if r * (1.35 - 0.35 * q.dot(dir)) < least:
					least = r * (1.35 - 0.35 * q.dot(dir))
					_shore = q
				break
	return _shore


## Морда длиннее тела столкновений: упёрлась в стену - зверь пятится, а не просовывает голову насквозь.
func _nose() -> bool:
	var f := Vector3(-sin(_yaw), 0, -cos(_yaw))
	var c := global_position + Vector3(0, height() * 0.62, 0)
	var L := length() * 0.55 + 0.15
	var h := G.ray(c, c + f * L, G.LAYER_BUILD | G.LAYER_TREE)
	if h.is_empty():
		return false
	var over := L - (h.position as Vector3).distance_to(c)
	move_and_collide(-f * minf(over, 0.12))
	return over > 0.03


var _nose_t := 0.0
var _tilt := Vector3.ZERO  # наклон ровного пола под ногами; ZERO - ход телом был не чистым, см. level
var _levels := 0  # сколько раз подряд обошёлся без хода телом


func _step(dir: Vector3, sp: float, dt: float) -> void:
	_nose_t -= dt
	if _nose_t < 0.0:
		_nose_t = 0.07 if _nose() else 0.3
		if _nose_t < 0.1 and state in ["walk", "idle"]:
			state = "idle"
			_t = maxf(_t, 1.5)
			_yaw += dt * 9.0 * (1.0 if get_instance_id() % 2 == 0 else -1.0)
			_animate(dt, 0.0)
			_face()
			return
	_rest -= dt
	if rests(self, sp, _rest):
		_animate(dt, 0.0)
		return
	if sp > 0.0:
		_turn_t -= dt
		if _turn_t < 0.0:
			_turn_t = 0.10
			_way = _avoid(dir)
			_way_off = dir.signed_angle_to(_way, Vector3.UP) if absf(dir.y) < 0.5 else 0.0
		dir = dir.rotated(Vector3.UP, _way_off)
		_yaw = lerp_angle(_yaw, atan2(-dir.x, -dir.z), 1.0 - exp(-dt * 6.0))
	var f := Vector3(-sin(_yaw), 0, -cos(_yaw)) * sp
	var firm := _tilt != Vector3.ZERO and _levels < 12 and sp <= 2.0 and state in ["idle", "walk"] and not _afloat and absf(velocity.y) < 0.1
	var v := Vector3(velocity.x, 0, velocity.z).lerp(f, 1.0 - exp(-dt * (18.0 if _bar and state == "hunt" else 7.0)))  # у воды упирается всеми лапами
	velocity = Vector3(v.x, velocity.y - 13.0 * dt, v.z)
	if _afloat:
		velocity.y = clampf((_wet - draft()) * 4.0, -1.2, 2.0)
	elif d.get("hop", false) and sp > 2.0 and is_on_floor():
		velocity.y = 2.6
	_rest = 0.2
	var was := global_position
	var led := false
	var since := Laps.open()
	if firm and sp <= 0.0 and v.length_squared() < 0.01:
		velocity.x = 0.0
		velocity.z = 0.0
	var floor_ := level(self, _tilt, _span) if firm else Vector3.ZERO
	if floor_ != Vector3.ZERO:
		_tilt = floor_
		_levels += 1  # раз в дюжину решений всё равно идёт телом
	else:
		led = slide(self, _span)
		# Проба была и не прошла - место неровное или тесное: четыре хода её не повторяет, см. Person.
		_levels = 12 + 4 if firm else 0 if _levels <= 12 else _levels - 1
		_tilt = get_floor_normal() if not led and is_on_floor() and not is_on_wall() and get_floor_normal().y > 0.985 else Vector3.ZERO
	Laps.shut(&"шаг зверей: ход", since)
	var gone := was.distance_to(global_position) + _ran
	if is_on_floor() and not is_on_wall() and sp > 0.0:
		_coast = coast(self, global_position - was, _span, INF if led else maxf(sp, G.flat(velocity).length()), _tilt)
	_face()
	if is_on_wall() and sp > 0.0 and gone < sp * dt * 0.5 and (is_on_floor() or _afloat):  # задел боком, но идёт - прыгать незачем
		# Перескочить порог или выбраться на берег, а камень под водой проплыть поверху.
		velocity.y = (4.4 if state != "hunt" or _hop() else velocity.y) if not _afloat or bank(global_position, Vector3(-sin(_yaw), 0, -cos(_yaw)), _wet) else 1.1
	if sp > 0.0 and gone < sp * dt * 0.25:
		_stuck += dt
		if _stuck > 1.2:
			_stuck = 0.0
			_fear = _fear.rotated(Vector3.UP, G.rng.randf_range(0.8, 2.2))
			if state == "walk":
				state = "idle"
				_t = 1.0
	_animate(dt, gone / dt)


## Впереди порог, а не стена и не закрытая дверь: в погоне на стену не прыгают.
func _hop() -> bool:
	var c := global_position + Vector3(0, 0.95, 0)
	return G.ray(c, c + Vector3(-sin(_yaw), 0, -cos(_yaw)) * (float(d.rad) + 0.7), G.LAYER_BUILD).is_empty()


## Не лезть в воду и с обрыва.
func _avoid(dir: Vector3) -> Vector3:
	if _afloat:
		return _ashore(dir)
	for a: float in [0.0, 0.7, -0.7, 1.4, -1.4, 2.4]:
		var q := dir.rotated(Vector3.UP, a)
		var p := global_position + q * 1.8
		var y := G.world.surface(p.x, p.z, global_position.y + 1.8)
		var l := G.world.water_level(p.x, p.z)
		var wet := l > -900.0 and l - y > _ford() and kind != "croc" and not (state == "hunt" and a == 0.0)
		if not tame and state == "walk" and Fauna.built(p, 0.7):
			continue  # в чужой дом дикий зверь сам не заходит
		if y > global_position.y - 2.2 and not wet:
			return q
	return -dir


## Доли шага для ног: перед левая, перед правая, зад левая, зад правая.
const WALK: Array[float] = [0.25, 0.75, 0.0, 0.5]
const TROT: Array[float] = [0.5, 0.0, 0.0, 0.5]
const GALLOP: Array[float] = [0.52, 0.64, 0.0, 0.12]
const LEGS: Array[String] = ["fl", "fr", "bl", "br"]


func _animate(dt: float, sp: float) -> void:
	_gait = sp
	var dist := global_position.distance_to(G.player.global_position)
	# Поодаль ноги переставляет через кадр: мелкого зверя так не разглядеть уже за два десятка шагов, крупного - дальше.
	if Engine.get_process_frames() - _posed < (2 if dist > minf(LAZY, 12.0 + 34.0 * float(d.rad)) else 1):
		return
	_posed = Engine.get_process_frames()
	var tick := get_physics_process_delta_time()
	dt = clampf((Engine.get_physics_frames() - _posed_step) * tick, tick, 0.4)
	_posed_step = Engine.get_physics_frames()
	if _flinch > 0.0:
		# Всем телом от удара: дёрнулся и выпрямился.
		_flinch = maxf(0.0, _flinch - dt * 3.6)
		var j := sin(_flinch * _flinch * PI)
		_body.rotation = Vector3(0.10 * j, 0.0, 0.16 * j * (1.0 if get_instance_id() % 2 == 0 else -1.0))
	if unseen(self):
		return
	_look_out(dt, dist)
	_sk.near(dist, 15.0)
	if dist > 70.0 or _shut and dist > Shade.REACH + 5.0:
		return
	var h := height() / maxf(0.3, _body.scale.y)
	var tm := Time.get_ticks_msec() * 0.001 + float(get_instance_id() % 97)
	var move := clampf(sp / maxf(0.25, float(d.w) * 0.6), 0.0, 1.0)
	var fast := clampf((sp - float(d.w) * 1.5) / maxf(0.6, float(d.r) * 0.55), 0.0, 1.0)
	if _sea > 0.5:
		move = 1.0
		fast = 0.0
	var hop: bool = d.get("hop", false)
	var low := kind == "croc"
	var swing := lerpf(0.42, 0.78, fast) * lerpf(0.5, 1.0, move) * (0.75 if low else 1.0)
	# Скок длиннее шага ноги: зверь пролетает часть пути.
	_walk = fmod(_walk + (Limbs.turn(sp * dt, h * lerpf(1.0, 1.9, fast) * (1.6 if hop else 1.0), swing) if _sea < 0.5 else dt * 6.5), TAU)
	if _sea < 0.5 and dist < 14.0 and move > 0.3 and float(d.rad) > 0.3 and not low and (sin(_walk) > 0.0) != _odd:
		_odd = not _odd
		G.snd.step(global_position, lerpf(-23.0, -15.0, fast), 0.18)
	var k := 1.0 - exp(-dt * 16.0)
	if _rear > 0.0:
		_stand(h, tm, k)
		return
	var gait: Array[float] = TROT if _sea > 0.5 else GALLOP if fast > 0.45 or hop else TROT if fast > 0.05 else WALK
	var two := kind == "chicken"
	for i in 4:
		if two and i < 2:
			continue
		var ph := _walk + gait[i] * TAU
		var back := i > 1
		var th := sin(ph) * swing * move + (0.10 * fast if back else 0.0)
		var knee := -maxf(0.0, cos(ph)) * lerpf(0.70, 1.35, fast) * move * (0.6 if low else 1.0)
		if back and not two:
			th += maxf(0.0, cos(ph)) * 0.18 * move
			knee *= 0.85
		_sk.pose(LEGS[i] + "1", Vector3(th, 0, 0), k)
		_sk.pose(LEGS[i] + "2", Vector3(knee, 0, 0), k)
	var bob := (absf(sin(_walk)) - 0.5) * h * 0.035 * move * (1.0 - fast)
	var leap := sin(_walk + 0.6)
	var pitch := leap * (0.16 if not hop else 0.26) * fast
	bob += maxf(0.0, cos(_walk + 2.0)) * h * (0.10 if not hop else 0.30) * fast
	if _sea > 0.0:
		# Плывёт: нос чуть вверх, спину качает волной, ноги бегут под водой.
		pitch = lerpf(pitch, 0.10, _sea)
		bob = lerpf(bob, sin(tm * 2.1) * h * 0.03, _sea)
	var gasp := sin(tm * 8.5) * _puff
	_sk.shift("root", Vector3(0, bob + (gasp * 0.018 - _puff * 0.02) * h, 0), k)
	var side := sin(_walk) * move * (1.0 - fast)
	var hunted := state == "hunt" and _bite > 0.0
	var lunge := smoothstep(1.15, 1.02, _bite) * smoothstep(0.55, 0.95, _bite) if hunted else 0.0
	var want := 0.0
	if state == "idle" and move < 0.1 and d.mood in ["flee", "calm", "angry"] and fmod(tm, 13.0) > 5.0 and dist > 5.0 and _puff <= 0.0:
		want = float(G.meta.animals[kind].graze)
	_graze = lerpf(_graze, want, 1.0 - exp(-dt * 2.6))
	_alarm = lerpf(_alarm, 1.0 if state in ["hunt", "flee", "warn"] else 0.0, 1.0 - exp(-dt * 5.0))
	_sk.pose("root", Vector3(pitch - _graze * 0.05 + lunge * 0.06, side * 0.05 if not low else side * 0.16, -side * 0.035), k)
	_sk.pose("chest", Vector3(-pitch * 1.25 - _graze * 0.05 + gasp * 0.05, -side * 0.05 if not low else side * -0.20, side * 0.02), k)
	var nod := sin(_walk * 2.0) * 0.05 * move * (1.0 - fast)
	var chew := sin(tm * 7.0) * 0.05 if _graze > 0.5 else 0.0
	var look := (sin(tm * 0.43) * 0.45 + sin(tm * 0.17) * 0.25) * (1.0 - move) * (1.0 - minf(1.0, _graze))
	if two:
		# Курица кивает: голова замирает и догоняет тело.
		nod = sin(_walk * 2.0) * 0.45 * move
		chew = maxf(0.0, sin(tm * 5.0)) * -0.35 if _graze > 0.5 else 0.0
	_sk.pose("neck", Vector3(-_graze * 0.70 - _alarm * 0.12 * fast - pitch * 0.5 + nod - lunge * 0.35 + chew + _sea * 0.22 - _puff * 0.42 + gasp * 0.05, look * 0.45, 0), k)
	_sk.pose("head", Vector3(-_graze * 0.30 + _alarm * 0.10 - nod * 0.8 + lunge * 0.55 - pitch * 0.2 - _sea * 0.12, look * 0.55, sin(tm * 0.6) * 0.06 * (1.0 - move)), k)
	var wag := 9.0 if kind == "dog" and tame else 2.4
	var amp := 0.55 if kind == "dog" and tame else 0.22
	if low:
		_sk.pose("tail", Vector3(0, sin(_walk - 0.8) * 0.26 * move + sin(tm * 0.8) * 0.10, 0), k)
		_sk.pose("tail2", Vector3(0, sin(_walk - 2.0) * 0.40 * move + sin(tm * 0.8 - 1.0) * 0.16, 0), k)
	else:
		_sk.pose("tail", Vector3(0.45 * fast + sin(tm * 1.3) * 0.04, sin(tm * wag) * amp, 0), k)
		_sk.pose("tail2", Vector3(0.30 * fast, sin(tm * wag - 0.9) * amp * 1.2, 0), k)


## Предупреждает: медведь встаёт на задние лапы, кабан наклоняет голову и роет землю.
func _stand(h: float, tm: float, k: float) -> void:
	var up := _rear if float(d.rad) > 0.5 else 0.0
	var paw := sin(tm * 9.0) * _rear
	_sk.shift("root", Vector3(0, h * 0.42 * up, 0), k)
	_sk.pose("root", Vector3(0.95 * up - 0.06 * _rear * (1.0 - up), 0, 0), k)
	_sk.pose("chest", Vector3(0.10 * up, 0, 0), k)
	_sk.pose("neck", Vector3(-0.55 * up - 0.45 * _rear * (1.0 - up), sin(tm * 5.0) * 0.12, 0), k)
	_sk.pose("head", Vector3(-0.15 * up, 0, sin(tm * 6.0) * 0.08), k)
	for i in 4:
		var back := i > 1
		_sk.pose(LEGS[i] + "1", Vector3(-0.95 * up if back else -0.55 * up + (0.5 * maxf(0.0, paw) * (1.0 - up) if i == 0 else 0.10 * paw * up), 0, 0), k)
		_sk.pose(LEGS[i] + "2", Vector3(0.0 if back else -0.5 * up - (0.7 * maxf(0.0, paw) * (1.0 - up) if i == 0 else 0.0), 0, 0), k)


## Горящий факел или головня в руке игрока: с огнём не спорят.
static func torch() -> bool:
	for s: Dictionary in [G.player.bag.left, G.player.bag.hand()]:
		if s.get("lit", false) and s.get("id", "") in ["torch", "brand"]:
			return true
	return false


## Между зверем и этим местом стена или закрытая дверь.
func _walled(p: Vector3) -> bool:
	return not G.ray(global_position + Vector3(0, minf(1.0, height() + float(d.rad)), 0), p + Vector3(0, 0.9, 0), G.LAYER_BUILD | G.LAYER_TERRAIN).is_empty()


## Зол, но сперва даёт уйти.
## Детей зверь добычей не считает: ребёнок убежит, а он займётся другим.
func _spares(foe: Node3D) -> bool:
	if foe is Person and (foe as Person).kid:
		(foe as Person).startle(global_position)
		return true
	return false


func _growl(foe: Node3D) -> void:
	if _spares(foe):
		return
	_foe = foe
	state = "warn"
	_t = d.warn
	voice(4.0, true, -0.06)
	if foe == G.player and Time.get_ticks_msec() > _told:
		_told = Time.get_ticks_msec() + 90000
		G.say(Lang.t("%s рычит: уходи!") % d.n, "bad")


static var _told := 0


func _warn(dt: float) -> void:
	if not is_instance_valid(_foe) or _foe.dead:
		state = "idle"
		_t = 2.0
		return
	var to := _foe.global_position - global_position
	_yaw = lerp_angle(_yaw, atan2(-to.x, -to.z), 1.0 - exp(-dt * 7.0))
	rotation.y = _yaw
	if _foe == G.player and torch():
		scare(_foe.global_position)
	elif _t < 0.0:
		if to.length() < 14.0 and not (_foe == G.player and (G.player.vehicle or G.player.deck)):
			chase(_foe)
		else:
			state = "idle"
			_t = 3.0


## Погнался.
func chase(foe: Node3D) -> void:
	if _spares(foe):
		return
	state = "hunt"
	_foe = foe
	_chase = 0.0
	_bar = false
	_bar_t = 0.0
	_gap = foe.global_position.distance_to(global_position)


## Бросил погоню: разворачивается и уходит, пока не отдышится.
func _drop_it() -> void:
	var from := _foe.global_position if is_instance_valid(_foe) else global_position
	state = "walk"
	_foe = null
	_bar = false
	_sulk = 12.0
	_t = 7.0
	_goal = global_position + ((global_position - from) * Vector3(1, 0, 1)).normalized().rotated(Vector3.UP, G.rng.randf_range(-0.6, 0.6)) * 12.0


## Можно ли до добычи дойти: в воду глубже пояса, на лестницу и сквозь стену зверь не лезет.
func _barred() -> bool:
	var to := _foe.global_position - global_position
	var flat := to * Vector3(1, 0, 1)
	if to.y > height() * 1.3 + 0.7 + flat.length() * 0.9 and flat.length() < 3.5:
		return true
	if kind == "croc" or flat.length() < 0.4:
		return false
	# С разбега не встать как вкопанному, поэтому смотрит на четыре метра вперёд. Стоя - так же: иначе встал, запрет снялся, пошёл глубже.
	for far: float in [0.9, 1.8, 2.7, 4.0]:
		var p := global_position + flat.normalized() * minf(far, flat.length())
		var l := G.world.water_level(p.x, p.z)
		if l > -900.0 and l - G.world.surface(p.x, p.z, global_position.y + 1.5) > _ford() and G.water.covers(Vector3(p.x, l - 0.3, p.z)):
			return true
	return false


## До какой глубины зверь заходит в воду сам: за добычей - по пояс.
func _ford() -> float:
	return minf(0.95, draft() * 0.85) if state == "hunt" else height() * 0.8


func _think(dt: float) -> void:
	var p := G.player
	var dist := global_position.distance_to(p.global_position)
	_rear = move_toward(_rear, 1.0 if state == "warn" else 0.0, dt * 3.5)
	if state == "hunt":
		_hunt(dt)
		return
	if state == "warn":
		_warn(dt)
		return
	if state == "flee":
		if d.has("zig"):
			# Петляет: каждые полсекунды в другую сторону.
			_zig -= dt
			if _zig < 0.0:
				_zig = G.rng.randf_range(0.45, 0.9)
				_odd_way = -_odd_way
				_fear = _away.rotated(Vector3.UP, _odd_way * G.rng.randf_range(0.5, 1.1))
		if _t < 0.0 or blown and dist > 10.0:
			state = "idle"
			_t = 3.0
		return
	if tame:
		if kind == "dog":
			for q in G.fauna.list:
				if not q.dead and q.state in ["hunt", "warn"] and q._foe == p and q.global_position.distance_to(global_position) < 18.0:
					chase(q)
					return
			if dist > 5.0:
				state = "follow"
				_goal = p.global_position
				if dist > 45.0 and not Brain.seen(global_position + Vector3(0, 0.6, 0), Rim.MAN):
					# Отстала: выбегает из-за спины, а не возникает у ног.
					var back := G.player.camera.global_basis.z * Vector3(1, 0, 1)
					var to := p.global_position + (back.normalized() if back.length() > 0.05 else Vector3.BACK) * 19.0
					if G.world.water_level(to.x, to.z) < -900.0:
						global_position = Vector3(to.x, G.world.top(to.x, to.z) + 0.3, to.z)
			else:
				state = "idle"
			return
		if love == G.sky.day() and _t < 0.0:
			_breed()
	var food: String = p.acts.hand_id()
	if d.has("feed") and (d.feed as Array).has(food) and dist < 9.0 and (d.mood != "flee" or trust > 0.0 or not p.want_run) and d.mood != "wild":
		state = "follow" if dist > 2.2 else "idle"
		_goal = p.global_position
		_t = 0.5
		return
	if state == "follow":
		state = "idle"
	var stealth := 0.45 if p.want_crouch else 1.4 if p.want_run and p.ground_speed() > 4.0 else 1.0
	match str(d.mood):
		"flee":
			# Загнанный подпускает ближе: стоит, оглядывается, дышит.
			if dist < 13.0 * stealth * (lerpf(0.55, 0.8, wind) if blown else 1.0) and not tame:
				scare(p.global_position)
				return
		"wild":
			var fire := G.fires.near_lit(global_position, 9.0)
			if fire:
				_fear = (global_position - fire.global_position) * Vector3(1, 0, 1)
				state = "flee"
				_t = 2.5
				return
			if dist < (20.0 if G.sky.is_night() else 13.0) * stealth and _roused(p, dist):
				if d.has("warn"):
					_growl(p)
				else:
					chase(p)
					voice(0.0, true)
				return
			if G.rng.randf() < dt * 0.05:
				for q in G.fauna.list:
					if not q.dead and q.d.mood in ["flee", "calm"] and not q.tame and _sulk <= 0.0 and q.global_position.distance_to(global_position) < 22.0:
						chase(q)
						return
		"angry":
			if dist < 4.5 * stealth and not tame and _roused(p, dist):
				_growl(p)
				return
	if _t < 0.0:
		if state == "idle" and not (G.sky.is_night() and d.mood != "wild" and G.rng.randf() < 0.8):
			state = "walk"
			var a := G.rng.randf() * TAU
			var r := G.rng.randf_range(4.0, 14.0) if not tame else G.rng.randf_range(2.0, 5.0)
			_goal = global_position + Vector3(cos(a) * r, 0, sin(a) * r)
			var bait := G.snares.lure(self)
			if bait != Vector3.INF:
				_goal = bait
				r = bait.distance_to(global_position)
			_t = r / float(d.w) + 1.0
			if _wet > 0.3 and kind != "croc":
				# Стоя по брюхо в воде, не бродят и не отдыхают: на берег.
				_shore_t = 0.0
				_goal = global_position + _ashore(Vector3(-sin(_yaw), 0, -cos(_yaw)), 0.12) * 14.0
				_shore_t = 0.0
				_t = 14.0 / float(d.w)
		else:
			state = "idle"
			_t = G.rng.randf_range(4.0, 14.0) if _wet < 0.3 or kind == "croc" else 0.5
	elif state == "walk" and G.flat(_goal - global_position).length() < 0.8:
		state = "idle"
		_t = G.rng.randf_range(3.0, 10.0)


## Готов ли броситься на игрока. Только что бросивший погоню не лезет снова, пока к нему не подойдут вплотную.
func _roused(p: Player, dist: float) -> bool:
	if p.dead or p.spared or p.vehicle or p.deck or _sulk > 0.0 and dist > 3.0 or blown and dist > 4.0 or torch():
		return false
	_bar_t -= 1.0
	if _bar_t > 0.0:
		return false
	_bar_t = 12.0  # сквозь стену не видит, а щупать её каждый шаг незачем
	if _walled(p.global_position):
		return false
	_bar_t = 0.0
	return true


func _hunt(dt: float) -> void:
	var far := maxf(float(d.get("quit", 34.0)), _gap + 4.0)
	var gap := _foe.global_position.distance_to(global_position) if is_instance_valid(_foe) else 1e9
	if gap > minf(far, 40.0) or _foe.dead or _foe == G.player and (G.player.vehicle or G.player.deck or G.player.spared):
		_drop_it()
		return
	_gap = minf(_gap, gap)
	_chase += dt * (2.5 if _bar else 1.0)
	if _chase > float(d.get("chase", 30.0)):
		_drop_it()
		return
	_goal = _foe.global_position
	var reach := length() * 0.5 + float(d.rad) + 0.85
	if hp < float(d.hp) * 0.25 and d.mood != "pet":
		scare(_foe.global_position)
		return
	if d.mood in ["wild", "angry"]:
		var fire := G.fires.near_lit(global_position, 5.5)
		if fire:
			scare(fire.global_position)
			return
		if gap < 6.0 and _foe == G.player and torch():
			scare(_foe.global_position)
			return
	_bar_t -= dt
	if _bar_t < 0.0:
		_bar_t = 0.1  # на бегу за десятую долю секунды - полметра вглубь
		_bar = _barred()
	if gap < reach and _bite <= 0.0 and _foe.global_position.y - global_position.y < height() * 1.3 + 0.7:
		if _walled(_foe.global_position):
			_bar = true
			return
		_bite = 1.15
		_chase = 0.0
		voice(0.0, false, 0.05)
		if _foe == G.player:
			G.player.hurt(float(d.dmg) * G.rng.randf_range(0.8, 1.2), Lang.t("убил ") + Lang.low(d.n))
		else:
			var dmg := float(d.get("dmg", 8)) * (0.6 if _foe is Person else 1.5)  # человек уворачивается и отбивается
			var foe := _foe
			foe.hurt(G.folk.defend.bite(self, foe, dmg) if foe is Person else dmg, global_position, self)


var _odd_way := 1.0


func scare(from: Vector3) -> void:
	if dead or tame and d.mood == "pet":
		return
	_away = ((global_position - from) * Vector3(1, 0, 1)).normalized()
	_fear = _away.rotated(Vector3.UP, G.rng.randf_range(-0.4, 0.4))
	state = "flee"
	_t = G.rng.randf_range(3.0, 6.0)


const RED := Color("a8332a")


## Рана ещё кровит: зверь слабеет на бегу, а на земле остаются капли - по ним его и находят. Отдаёт, умер ли.
func _ooze(dt: float) -> bool:
	var v := minf(_bleed, dt * maxf(0.12, _bleed * 0.035))
	_bleed -= v
	if _bleed < 0.05:
		_bleed = 0.0
	hp -= v
	_drops -= maxf(velocity.length(), float(d.r) * 0.5 if state == "flee" else 0.0) * dt
	if _drops < 0.0 and v > 0.0:
		_drops = G.rng.randf_range(1.0, 1.9)
		G.fauna.stain(global_position, 0.6 + 0.5 * float(d.rad))
	if hp > 0.0:
		return false
	_die()
	return true


static var _hides: Dictionary = {}  # вид -> грани простого тела, по ним ищем место раны


static func hide_of(k: String) -> TriangleMesh:
	if not _hides.has(k):
		Laps.asked(&"шкура")
		_hides[k] = G.people("a_" + k + "_far").generate_triangle_mesh()
	return _hides[k]


## Точка на шкуре, куда приходится удар со стороны from в точку to: [место, наружу].
func _skin(from: Vector3, to: Vector3) -> Array:
	var tm := hide_of(kind)
	var xf := _sk.mi.global_transform
	var inv := xf.affine_inverse()
	var out := (from - to).normalized() if from.distance_to(to) > 0.01 else Vector3.UP
	var h := tm.intersect_segment(inv * (to + out * 2.5), inv * to) if tm else {}
	return [to + out * float(d.rad) * 0.7, out] if h.is_empty() else [xf * (h.position as Vector3), (xf.basis * (h.normal as Vector3)).normalized()]


## Отметина от удара: комок красного пластилина на шкуре. Больше трёх не лепим.
func _mark(p: Vector3, out: Vector3) -> void:
	if _marks.size() > 2:
		var old: Node3D = _marks.pop_front()
		if is_instance_valid(old):
			old.queue_free()
	var bone := BoneAttachment3D.new()
	_sk.add_child(bone)
	bone.bone_name = "head" if p.distance_to(head()) < float(d.rad) * 0.7 else "chest" if to_local(p).z < 0.0 else "root"
	var n := MeshInstance3D.new()
	n.mesh = G.fauna.dab()
	Shade.cast(n, false)
	bone.add_child(n)
	var big := clampf(float(d.rad) * 0.12, 0.018, 0.055) * G.rng.randf_range(0.85, 1.15)
	var side := out.cross(Vector3.UP if absf(out.y) < 0.9 else Vector3.RIGHT).normalized()
	n.global_transform = Transform3D(Basis(side, out, side.cross(out)) * Basis.from_scale(Vector3(big * 1.3, big * 0.35, big)), p)
	_marks.append(bone)


## at - куда пришёлся удар, INF - неважно.
func hurt(dmg: float, from: Vector3, who: Node3D, at := Vector3.INF) -> void:
	if dead:
		return
	hp -= dmg
	_bleed = minf(float(d.hp) * 0.45, _bleed + dmg * (0.22 if d.mood == "wild" else 0.55))
	_flinch = 1.0
	_bite = maxf(_bite, 0.30)
	var wound := _skin(from + Vector3(0, 1.3, 0), at if at != Vector3.INF else global_position + Vector3(0, height() * 1.05, 0))
	var to: Vector3 = wound[0]
	Fx.burst(to, RED, 9, 2.0, 0.035)
	G.snd.at("thud", to, -5.0, 0.25)
	voice(2.0, d.has("cry") and kind == "horse", 0.12)
	_mark(to, wound[1])
	G.fauna.stain(global_position + Vector3(G.rng.randf_range(-0.3, 0.3), 0, G.rng.randf_range(-0.3, 0.3)), 0.7 + 0.6 * float(d.rad))
	if is_on_floor() and yoke == null and not rider:
		velocity += ((global_position - from) * Vector3(1, 0, 1)).normalized() * clampf(0.5 / float(d.rad), 0.8, 2.4)
	# Судят за деревенскую скотину, а не за всякого зверя у загона: волк, который её режет, ничей. Досталось ей в драке со зверем, и она
	# жива - промахнулся, с кем не бывает.
	if who == G.player and G.folk.villages.has(own) and (hp <= 0.0 or not G.fauna.list.any(func(c: Creature) -> bool: return Defend.wild(c) and c.global_position.distance_to(global_position) < 7.0)):
		G.folk.gossip.spoil(global_position, "steal", Gossip.BEAST, {"beast": true, "kind": kind, "cost": float(Folk.price("meat")) * 8.0}, G.folk.villages[own])
	if hp <= 0.0:
		# Добыча игрока и его людей ждёт хозяина, а убитого жителями или хищником деревня вправе прибрать.
		if who is Person and not (who as Person).brain is Mate or who is Creature and not (who as Creature).tame:
			set_meta("free", true)
		_die()
		return
	if who == G.player and tame and own == "":  # деревенская так и остаётся деревенской
		tame = false
		trust = 0.0
	if d.mood in ["wild", "angry", "pet"] and who:
		if state != "hunt" or _foe != who:
			chase(who)
		_chase = 0.0
		for q in G.fauna.list:
			if q.kind == kind and not q.dead and q.global_position.distance_to(global_position) < 14.0 and q.state != "hunt":
				q.chase(who)
	else:
		scare(from)
		for q in G.fauna.list:
			if q.kind == kind and q != self and q.global_position.distance_to(global_position) < 16.0:
				q.scare(from)


func _die() -> void:
	_shut = false
	_sk.shut = false
	_sk.near(global_position.distance_to(G.player.global_position), 15.0)
	dead = true
	hp = 0.0
	state = "dead"
	_t = 0.0
	_bleed = 0.0
	_flinch = 0.0
	_body.rotation = Vector3.ZERO
	collision_mask = G.LAYER_TERRAIN | G.LAYER_BUILD
	if rider:
		G.player.dismount()
	G.snd.at("thud", global_position, -4.0)
	G.hud.tips.did("hunt")


func _lie(dt: float) -> void:
	_t += dt
	if _form_key == 0 and _lain >= 1.5 and global_position.distance_squared_to(G.player.global_position) < 144.0:
		look()  # грани готовят заранее, а не в тот миг, когда на тушу взглянули
	_lain += dt
	if _laid and _lain > 4.0 and _t < Sky3D.DAY * 1.2 and is_on_floor():
		return  # улёгся: кости и бок уже на месте
	_rot = minf(1.0, _rot + dt * 2.2)
	_body.rotation.z = smoothstep(0.0, 1.0, _rot) * PI * 0.5
	_body.position.y = smoothstep(0.0, 1.0, _rot) * float(d.rad) * 0.75
	if _rot >= 1.0 and not _laid:
		# Тело для столкновений ложится вместе со зверем: бок там, где его видно, а не столбик на месте бывших ног.
		_laid = true
		var cs := get_child(0) as CollisionShape3D
		var sp := cs.shape as CapsuleShape3D
		var r := float(d.rad) * _body.scale.x
		sp.radius = r * 0.9
		sp.height = maxf(sp.radius * 2.02, length() * _body.scale.z * 0.8)
		cs.transform = Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(-height(), r * 0.95, 0))
	var soft := 1.0 - exp(-dt * 4.0)
	for q in LEGS:
		_sk.pose(q + "1", Vector3(0.22 if q[0] == "f" else -0.18, 0, 0), soft)
		_sk.pose(q + "2", Vector3(-0.30, 0, 0), soft)
	for q: String in ["root", "chest", "tail", "tail2"]:
		_sk.pose(q, Vector3.ZERO, soft)
	_sk.pose("neck", Vector3(-0.35, 0, 0), soft)
	_sk.pose("head", Vector3(-0.15, 0, 0), soft)
	velocity = Vector3(velocity.x * 0.9, velocity.y - 13.0 * dt, velocity.z * 0.9)
	if not is_on_floor() or _t < 2.0:
		slide(self, dt)
	# Туша портится: через сутки мясо пропадает.
	if _t > Sky3D.DAY * 1.2 and Rim.hidden(global_position):  # на глазах туша не тает
		queue_free()
		G.fauna.list.erase(self)


# --- что с ним можно сделать


func options(a: Acts) -> void:
	var p := G.player
	var b := p.bag
	var id := a.hand_id()
	a.label = title()
	if dead:
		_carcass(a)
		return
	if hp < float(d.hp):
		a.bar = clampf(hp / float(d.hp), 0.0, 1.0)
	if d.has("feed") and (d.feed as Array).has(id):
		a.list.append(Acts.act(Lang.t("Покормить"), id, "put", 0.5, func() -> void: _feed(id)))
	if tame and grown >= 1.0:
		if kind in ["cow", "goat"] and id == "bucket":
			if milk_day != G.sky.day():
				a.list.append(Acts.act(Lang.t("Подоить"), "bucket_milk", "take", 1.2, func() -> void:
					milk_day = G.sky.day()
					b.use_hand()
					b.gain({"id": "bucket_milk", "n": 1})
					G.snd.at("splash1", global_position, -10.0)))
			else:
				a.label += Lang.t(": сегодня уже доили")
		if d.has("wool") and a.hand_kind() == "knife":
			if G.sky.day() - wool_day >= 2:
				a.list.append(Acts.act(Lang.t("Остричь"), "wool", "stab", 1.2, func() -> void:
					wool_day = G.sky.day()
					b.wear_hand()
					b.gain({"id": "wool", "n": int(d.wool)}, global_position)))
			else:
				a.label += Lang.t(": шерсть ещё не отросла")
		if d.get("ride", false):
			if saddled:
				a.list.append(Acts.act(Lang.t("Сесть верхом"), "saddle", "", 0.0, func() -> void:
					rider = true
					p.mount = self
					G.hud.tips.did("ride")))
			elif id == "saddle":
				a.list.append(Acts.act(Lang.t("Оседлать"), "saddle", "put", 0.8, func() -> void:
					saddled = true
					b.use_hand()
					G.snd.at("equip", global_position)))
			else:
				a.label += Lang.t(": нужно седло")
	var k := a.hand_kind()
	var hit := Acts.act(Lang.t("Ударить"), id if id != "" else "@hand", "stab" if k in ["spear", "knife"] else "chop", 0.62, func() -> void: a.strike(self), true)
	if tame:
		a.list.append(Rank.low(hit) if k in ["spear", "axe", "knife"] else Rank.small(hit))  # своего зверя случайно не бьют
	elif Items.get_def(id).has("food"):
		a.list.append(Rank.low(hit))
	elif k in ["spear", "axe", "knife"] or a.list.is_empty():
		a.list.push_front(hit)
	else:
		a.list.append(hit)


func _feed(id: String) -> void:
	G.player.bag.use_hand()
	G.snd.at("eat1", global_position, -4.0)
	hp = minf(d.hp, hp + 15.0)
	_bleed = 0.0
	trust += 1.0
	if not tame and trust >= float(d.tame):
		tame = true
		G.say(Lang.t("%s тебе доверяет") % d.n, "ok")
		G.hud.tips.did("tame")
		if d.has("to"):
			G.fauna.turn_into(self, d.to)
			return
	elif tame and grown >= 1.0:
		love = G.sky.day()
		_t = 2.0


func _breed() -> void:
	for q in G.fauna.list:
		if q != self and q.kind == kind and q.tame and not q.dead and q.love == love and q.grown >= 1.0 and q.global_position.distance_to(global_position) < 9.0:
			if not Rim.hidden(global_position) and not Comings.behind(global_position):
				return  # малыша увидят, когда отвернутся и придут снова
			love = -9
			q.love = -9
			var c := G.fauna.add(kind, (global_position + q.global_position) * 0.5 + Vector3(0, 0.3, 0))
			c.tame = true
			c.trust = 9.0
			c.grown = 0.0
			c.own = own if own == q.own else ""
			G.say(Lang.t("Родился детёныш"), "ok")
			return


static var _trunks: Dictionary = {}


## Середина туловища, без ног, шеи и хвоста: сюда входит вертел.
static func trunk(k: String) -> Vector3:
	if not _trunks.has(k):
		Laps.asked(&"туловище")
		var a := G.people("a_" + k).surface_get_arrays(0)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var b: PackedInt32Array = a[Mesh.ARRAY_BONES]
		var w: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
		var n := b.size() / maxi(1, v.size())
		var box := AABB()
		for i in v.size():
			var top := 0
			for j in n:
				if w[i * n + j] > w[i * n + top]:
					top = j
			if b[i * n + top] < 2:
				box = AABB(v[i], Vector3.ZERO) if box.size == Vector3.ZERO and box.position == Vector3.ZERO else box.expand(v[i])
		_trunks[k] = Vector3(0, box.get_center().y, box.get_center().z)
	return _trunks[k]


## Тело зверя без жизни: на плече, на вертеле. Длина и высота - из G.meta.
static func prop(k: String, bare: bool, left := 1.0) -> Node3D:
	var n := Node3D.new()
	var sk := Limbs.new()
	n.add_child(sk)
	sk.setup("a_" + k, G.meta.beast, G.meta.beast_parent, "solid:skin")
	for q in LEGS:
		sk.pose(q + "1", Vector3(0.9 if q[0] == "f" else -0.9, 0, 0), 1.0)
		sk.pose(q + "2", Vector3(-0.5 if q[0] == "f" else 0.4, 0, 0), 1.0)
	sk.pose("neck", Vector3(-0.35, 0, 0), 1.0)
	if bare:
		sk.strip(k)
	if left < 0.99:
		sk.ready.connect(func() -> void: Remains.dress(sk, left))
	return n


## Сколько весит туша на плече.
func kilos() -> float:
	return snappedf(clampf(float(meat_left) * 3.2 + (0.0 if skinned else float(d.get("hide", 0)) * 2.0) + float(d.get("bone", 0)) * 1.2, 1.5, 62.0) * lerpf(0.4, 1.0, grown), 0.1)


## Шкура снята: видно мясо.
func flay() -> void:
	skinned = true
	for n: Node in _body.find_children("*", "MeshInstance3D", true, false):
		(n as MeshInstance3D).set_instance_shader_parameter("tint", Color(0.95, 0.42, 0.36))
	_sk.strip(kind)


## Срезать один кусок: туша худеет до костей.
func slice() -> void:
	meat_left -= 1
	Fx.burst(global_position + Vector3(0, 0.4, 0), Color("b03a30"), 5, 1.0, 0.03)
	Remains.dress(_sk, float(meat_left) / Remains.full(kind))


## Туша как вещь: на плечо, на вертел.
func as_load() -> Dictionary:
	return {"id": "carcass", "n": 1, "kind": kind, "bare": skinned, "meat": meat_left, "kg": kilos(), "grown": grown, "age": snappedf(_t, 1.0)}


func shoulder() -> void:
	var a := G.player.acts
	if a.shoulder(as_load()):
		G.fauna.list.erase(self)
		queue_free()


func _carcass(a: Acts) -> void:
	var b := G.player.bag
	if skinned and meat_left <= 0:
		a.label = Lang.t("Кости: ") + Lang.low(d.n)
		a.list.append(Acts.act(Lang.t("Собрать кости"), "bone", "take", 0.6, func() -> void:
			b.gain({"id": "bone", "n": int(d.bone)}, global_position)
			G.fauna.list.erase(self)
			queue_free()))
		return
	a.label = Lang.t("Туша: ") + Lang.low(d.n)
	if meat_left > 0 and _rot > 0.8:
		a.list.append(Acts.act(Lang.t("Взвалить"), "carcass", "take", 0.6, shoulder))
	var knife := a.hand_kind() in ["knife", "axe"] or a.hand_id() == "flint"
	var have := knife or not b.tool_of("knife").is_empty()
	if not have:
		a.label += Lang.t(". Нужен нож или кремень")
		return
	var clean := 1.0 if not b.tool_of("knife").is_empty() else 0.6
	if not skinned:
		a.list.append(Acts.act(Lang.t("Ощипать") if d.has("feather") else Lang.t("Снять шкуру"), "feather" if d.has("feather") else "hide", "stab", 1.6, func() -> void:
			flay()
			G.snd.at("knife", global_position)
			if d.has("feather"):
				b.gain({"id": "feather", "n": int(d.feather)}, global_position)
			var h := maxi(1, int(round(float(d.get("hide", 0)) * clean)))
			if d.get("hide", 0) > 0:
				b.gain({"id": "hide", "n": h}, global_position)
			G.hud.tips.did("skin")))
	elif meat_left > 0:
		a.label += Lang.t(", кусков мяса: %d") % meat_left
		a.list.append(Acts.act(Lang.t("Разделать"), "poultry" if d.has("poultry") else "meat", "stab", 0.9, func() -> void:
			G.snd.at("knife", global_position, -3.0)
			slice()
			b.gain({"id": "poultry" if d.has("poultry") else "meat", "n": 1, "f": clampf(1.0 - _t / Sky3D.DAY, 0.15, 1.0)}, global_position)
			if meat_left <= 0:
				if d.has("fat"):
					b.gain({"id": "fat", "n": int(d.fat)}, global_position)
				_t = 0.0
				if int(d.get("bone", 0)) <= 0:
					G.fauna.list.erase(self)
					queue_free(), true))
	if a.hand_kind() == "knife" or a.hand_id() == "flint":
		# Нож уже в руке: значит, разделывают, а не несут.
		a.list.push_front(a.list.pop_back())


# --- верхом


func ride(stick: Vector2, yaw: float, run: bool, jump: bool) -> void:
	_ride = stick
	_ride_yaw = yaw
	_ride_run = run
	_ride_jump = jump


func _ridden(dt: float) -> void:
	var dir := (Vector3(-sin(_ride_yaw), 0, -cos(_ride_yaw)) * -_ride.y + Vector3(cos(_ride_yaw), 0, -sin(_ride_yaw)) * _ride.x)
	var sp: float = (d.r if _ride_run else float(d.r) * 0.55) * minf(1.0, dir.length())
	if _ride_jump and is_on_floor():
		velocity.y = 6.0
	if dir.length() < 0.1:
		_step(Vector3.ZERO, _wade(0.0, dt), dt)
	else:
		_step(dir.normalized(), _wade(sp, dt), dt)


## В упряжке: идёт на своём месте перед повозкой.
func _pull(dt: float) -> void:
	if not is_instance_valid(yoke) or yoke.lost:
		yoke = null
		return
	var i := yoke.team.find(self)
	if i < 0:
		yoke = null
		return
	var to := yoke.shaft(i)
	to.y = G.world.surface(to.x, to.z, to.y + 1.5)
	var d2 := to - global_position
	if d2.length() > 9.0:
		yoke.team.erase(self)
		yoke = null
		return
	_yaw = lerp_angle(_yaw, yoke.global_rotation.y, 1.0 - exp(-dt * 6.0))
	global_position = global_position.lerp(to, 1.0 - exp(-dt * 9.0))
	rotation.y = _yaw
	velocity = Vector3.ZERO
	_animate(dt, absf(yoke.linear_velocity.dot(-yoke.global_basis.z)))


func save() -> Dictionary:
	return {"k": kind, "p": G.arr(global_position), "hp": hp, "tame": tame, "trust": trust, "grown": grown, "sad": saddled, "milk": milk_day, "wool": wool_day, "v": own}


func restore(q: Dictionary) -> void:
	hp = q.hp
	tame = q.tame
	trust = q.trust
	grown = q.grown
	saddled = q.sad
	milk_day = int(q.milk)
	wool_day = int(q.wool)
	own = str(q.get("v", ""))
	if not q.has("v") and tame and Gossip.theirs(global_position, "pen"):
		# Запись прежних версий: в загоне деревни стоит её скотина.
		var v := G.folk.at(global_position, 60.0)
		own = str(v.id) if Folk.STYLE[v.style].pet == kind else ""
