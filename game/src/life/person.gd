class_name Person
extends CharacterBody3D
## Житель деревни: работает днём, сидит у огня вечером, спит ночью. Скелет двигается кодом.

var village: Dictionary
var index := 0  # номер среди жителей: по нему узнают обиженного
var brain: Brain = null
var guest := false  # пришлый: воин, путник, вредитель
var pname := Lang.t("Иван")
var role := "farmer"
var woman := false
var hp := 60.0
var dead := false
var home := Vector3.ZERO
var job := Vector3.ZERO
var state := "idle"
var seed_v := 0
var _sk: Limbs
var _goal := Vector3.ZERO
var _t := 0.0
var _walk := 0.0
var _yaw := 0.0
var _stuck := 0.0
var _work := 0.0
var _tool: MeshInstance3D
var _angry := 0.0
var _bite := 0.0
var _talk := 0.0
var _odd := false  # какой ногой ступил последний раз
var _wave := 0.0
var _meet := 0.0
var kid := false
var _full := 1.0  # рост взрослым
var _steps: Array = []  # что делает по поручению артели: см. Crew
var _on := false  # дошёл и работает
var _left := 0.0
var _beat_t := 0.0
var _bench := false  # поставил перед собой козлы: уберёт, как закончит, см. Toil
var _struck := 0.0  # сколько прошло с прошлой проверки, есть ли что бить
var _load: MeshInstance3D
var stroll := 0.0  # с какой скоростью шагает, пока его ведёт общее дело (шаг «ride»)
var bearing := false  # держит на плечах конец общей ноши
var _scare := 0.0
var alarm: Dictionary = {}  # рядом хищник: дерётся или прячется, см. Defend


## Одежда по ремеслу: [рубаха, штаны]. Цвета - из рендеров-образцов.
const UNIFORM: Dictionary = {"smith": ["b9835a", "4a4038"], "guard": ["35557f", "5c4a3c"], "captain": ["a63f35", "e9dcc2"], "sailor": ["c94f3a", "35557f"]}
const LEGS: Array[String] = ["35557f", "5c4a3c", "4a4038", "6b7f4a"]
const SKIRTS: Array[String] = ["b5583f", "4f8f8a", "35557f", "6b7f4a"]
const HAIR: Array[String] = ["5b3a25", "2f2622", "a35a2c", "c9a05a", "8e8b88"]

var wear := ""  # особая одежда: стражник, матрос, капитан
var dressed := ""  # что на нём сейчас, см. Dress


## Рубаха; у молодой женщины этой краской идёт юбка, а светлая слилась бы с передником.
static func top(s: int, body: String, pal: Array) -> Color:
	return legwear(s, true) if body == "woman0" else pal[(s / 11) % pal.size()]


static func legwear(s: int, lady: bool) -> Color:
	var list := SKIRTS if lady else LEGS
	return Color(list[(s / 13) % list.size()])


static func mane(s: int, v: Dictionary, young := false) -> Color:
	return Color(HAIR[(s / 17) % (2 if (Folk.STYLE[v.style].skin as Color).r < 0.85 else HAIR.size() - int(young))])  # седых детей не бывает


## Имя жителя номер i, когда самого человека ещё нет.
static func name_of(v: Dictionary, i: int) -> String:
	return Kin.name_of(v, i)


func setup(v: Dictionary, i: int) -> void:
	village = v
	index = i
	seed_v = Kin.seed_of(v, i)
	woman = seed_v % 2 == 0 and wear == ""
	pname = Kin.name_of(v, i)
	if seed_v % 2 == 0 and not woman:
		pname = Kin.full(Kin._by_seed(seed_v + 1, i))  # стражу и матросов по номеру женщины играет мужчина
	collision_layer = G.LAYER_BODY
	collision_mask = G.SOLID
	platform_floor_layers = 0
	floor_snap_length = 0.4
	floor_max_angle = deg_to_rad(55)
	var cs := CollisionShape3D.new()
	var c := CapsuleShape3D.new()
	c.radius = 0.26
	c.height = 1.7
	cs.shape = c
	cs.position.y = 0.85
	add_child(cs)
	_sk = Limbs.new()
	add_child(_sk)
	var l := Dress.look(v, i, role, wear)
	_sk.lazy = true
	_sk.setup(l.name, G.meta.rig, G.meta.parent, "person")
	Dress.paint(_sk.mi, l)
	dressed = l.sign + l.name
	_full = lerpf(0.94, 1.04, float((seed_v / 19) % 100) / 100.0)
	scale = Vector3.ONE * _full
	var at := BoneAttachment3D.new()
	_sk.add_child(at)
	at.bone_name = "handR"
	_tool = MeshInstance3D.new()
	Shade.cast(_tool, true, false, true)
	_tool.material_override = G.mat("solid")
	_tool.position = Vector3(0, -0.02, -0.06)
	_tool.rotation = Vector3(deg_to_rad(-80), 0, 0)
	at.add_child(_tool)
	_yaw = float(seed_v % 628) / 100.0
	_load = G.model("p_log", self)
	_load.visible = false


var _dine := 0.0
var _dish: Node3D = null
var cup := false  # вместо миски кружка: в таверне


## Сесть за еду: миска в левой руке, правой подносит ко рту. В голодной деревне мисок не видно.
func dine(t: float, what := "") -> void:
	if brain == null and Larder.hungry(village):
		return
	_dine = t
	if what == "":
		what = MENU[absi(hash([seed_v, G.sky.day(), int(G.sky.hour()) / 5])) % MENU.size()]
	if what != _food:
		_food = what
		_bowl(false)


const MENU: Array[String] = ["stew", "soup", "bread", "porridge", "meat_cooked", "stew", "fish_cooked", "soup", "potato_baked"]
var _food := "stew"  # что ест: это и видно в руке


func _bowl(on: bool) -> void:
	if on == (_dish != null):
		return
	if not on:
		_dish.queue_free()
		_dish = null
		return
	_dish = BoneAttachment3D.new()
	_sk.add_child(_dish)
	(_dish as BoneAttachment3D).bone_name = "handR" if cup else "handL"
	if cup:
		var c := G.model("", _dish)
		c.mesh = Tavern.mug()
		c.position = Vector3(0, -0.04, -0.09)
		c.rotation.x = deg_to_rad(-75.0)
		return
	var d := Items.get_def(_food)
	if d.get("back", "") == "bowl":
		var m := G.item_model({"id": _food, "n": 1}, _dish)
		m.position = Vector3(0, -0.02, -0.10)
		m.rotation.x = deg_to_rad(-75.0)
		m.scale = Vector3.ONE * 1.25
		return
	# Хлеб, мясо, рыбу и яблоко держат правой и подносят ко рту.
	(_dish as BoneAttachment3D).bone_name = "handR"
	var m := G.item_model({"id": _food, "n": 1}, _dish)
	var a := m.mesh.get_aabb()
	var k := clampf(0.26 / maxf(a.size.x, maxf(a.size.y, a.size.z)), 0.6, 1.6)
	m.scale *= k
	m.rotation.x = deg_to_rad(-75.0)
	m.position = Vector3(0, -0.05, -0.05) - m.basis * a.get_center()


## Ребёнок: ростом меньше, работать не ходит, бегает по деревне.
func make_kid(k: float) -> void:
	kid = true
	role = "child"
	grow(k)
	Dress.don(self, Dress.of(self))


## Ребёнок растёт: k - сколько успел, 0..1.
func grow(k: float) -> void:
	scale = Vector3.ONE * _full * lerpf(0.46, 0.86, k)


func flee(from: Vector3) -> void:
	_drop_steps()
	_scare = 3.5
	_goal = global_position + ((global_position - from) * Vector3(1, 0, 1)).normalized() * 14.0


## Детей ранить нельзя никому и ничем: ребёнок пугается, кричит и бежит к взрослым. who - кто напугал, если это игрок, взрослые вступятся.
## hit - задел самого ребёнка, а не замахнулся рядом.
func startle(from: Vector3, who: Node3D = null, hit := true) -> void:
	if not kid or dead:
		return
	var fresh := _scare < 2.0
	if alarm.is_empty() and not tied and collision_layer != 0:
		if state in ["sleep", "sit"] or _lying:
			_get_up()
		state = "walk"
		_talk = 0.0
		var to := _to_grown(from)
		if to == Vector3.INF:
			flee(from if G.flat(from - global_position).length() > 0.3 else global_position + global_basis.z)
		else:
			_drop_steps()
			_goal = to
			_scare = clampf(G.flat(to - global_position).length() / 4.6 + 1.0, 3.5, 9.0)
	if not fresh:
		return
	G.snd.say(self, "hurt", 4.0)
	if who == G.player:
		_defended(hit)


## К кому бежать: ближайший взрослый, но не мимо того, кто напугал. Встать у него за спиной.
func _to_grown(from: Vector3) -> Vector3:
	var best := Vector3.INF
	var bd := 34.0
	var off := (global_position - from) * Vector3(1, 0, 1)
	for q in G.folk.people:
		if not is_instance_valid(q) or q.kid or q.guest or q.dead or not is_same(q.village, village) or q.brain is War.Warrior:
			continue
		var v := (q.global_position - global_position) * Vector3(1, 0, 1)
		if v.length() > bd or off.length() < 12.0 and v.length() > 1.0 and v.normalized().dot(off.normalized()) < -0.2:
			continue
		bd = v.length()
		best = q.global_position + ((q.global_position - from) * Vector3(1, 0, 1)).normalized() * 1.4
	return best


static var _scold := 0


## Взрослые вступаются за ребёнка: на замах злятся, за попадание спрос как за удар.
func _defended(hit: bool) -> void:
	if village.is_empty() or guest or not G.folk.trial.now.is_empty() or not hit and Time.get_ticks_msec() < _scold:
		return
	_scold = Time.get_ticks_msec() + 3000  # один замах - один окрик, сколько бы детей ни испугалось
	var near: Array[Person] = []
	for q in G.folk.people:
		if is_instance_valid(q) and _adult_near(q):
			near.append(q)
	if near.is_empty():
		return
	near.sort_custom(func(a: Person, b: Person) -> bool: return a.global_position.distance_squared_to(global_position) < b.global_position.distance_squared_to(global_position))
	G.snd.say(near[0], "no", 3.0)
	G.say(Lang.t("%s: не тронь ребёнка!") % near[0].pname, "bad")
	village.rep = int(village.rep) - (15 if hit else 4)
	if hit:
		G.folk.gossip.bad(village, "hit", 15, true, {"saw": near[0].index, "victim": index, "proof": 1.0})
	if G.folk.trial.now.is_empty():
		_rile(12.0 if hit else 5.0)


func _adult_near(q: Person) -> bool:
	return is_same(q.village, village) and not q.kid and not q.guest and not q.dead and q.brain == null and q.state != "sleep" and q.global_position.distance_to(global_position) < 18.0


## Взрослые рядом злятся. Дети не дерутся: им бы за чью-нибудь спину.
func _rile(t: float) -> void:
	for q in G.folk.people:
		if is_instance_valid(q) and q.village == village and not q.kid and q.global_position.distance_to(global_position) < 18.0:
			q._angry = t


## Игрок замахнулся на человека: дети рядом разбегаются.
static func scatter(at: Vector3) -> void:
	for q: Person in G.folk.people.duplicate():
		if is_instance_valid(q) and q.kid and not q.dead and q.global_position.distance_to(at) < 6.0:
			q.startle(G.player.global_position, G.player, false)


var _leap := 0.0  # отбегает от падающего дерева
var _leap_to := Vector3.ZERO


## Дерево валится сюда: в сторону, а потом снова за дело.
func leap(side: Vector3) -> void:
	if dead or tied or _lying or state == "sleep" or collision_layer == 0:
		return
	_leap = 1.1
	_leap_to = side


func title() -> String:
	if kid:
		return pname + (Lang.t(", девочка") if woman else Lang.t(", мальчик"))
	var post := G.folk.elder.rank(self)
	if post != "":
		return "%s, %s" % [pname, post]
	return "%s, %s" % [pname, {"farmer": Lang.t("земледелец"), "builder": Lang.t("строитель"), "trader": Lang.t("торговец"), "smith": Lang.t("кузнец"), "hunter": Lang.t("охотник"), "fisher": Lang.t("рыбак"), "weaver": Lang.t("ткач")}.get(role, Lang.t("житель")) if not woman else {"farmer": Lang.t("земледелица"), "builder": Lang.t("строитель"), "trader": Lang.t("торговка"), "smith": Lang.t("кузнец"), "hunter": Lang.t("охотница"), "fisher": Lang.t("рыбачка"), "weaver": Lang.t("ткачиха")}.get(role, Lang.t("жительница"))]


const DOING := {"chop": "axe", "cut": "axe", "dig": "pick", "ore": "pick", "saw": "saw", "build": "hammer", "forge": "hammer", "paint": "brush"}
const TRADE := {"farmer": "hoe", "builder": "hammer", "smith": "hammer", "hunter": "axe"}


func _want_tool() -> String:
	if not alarm.is_empty():
		return str(alarm.tool)
	if brain and _steps.is_empty():
		return brain.tool
	if not _steps.is_empty() and _on and _steps[0].do == "eat":
		return str(_steps[0].food)  # ест с руки
	if not _steps.is_empty() and _on and _steps[0].do == "quench":
		return "bucket" if _steps[0].wet else Folk.arm(village, "shovel")
	if not _steps.is_empty() and _on and _steps[0].has("tool"):
		return Folk.arm(village, _steps[0].tool)
	if not _steps.is_empty():
		return Folk.arm(village, DOING.get(_steps[0].do, "")) if _on and _steps[0].do != "aim" else "bow" if _steps[0].has("track") else ""
	if state != "work":
		return "torch" if G.sky.is_night() and state == "walk" else ""
	if _deed != "":
		return ""
	return "rod" if role == "fisher" else Folk.arm(village, TRADE.get(role, ""))


var hover := 0.0  # сколько ещё ждать, пока под ногами появится мостовая
var _acc := randf() * 0.05  # сколько прошло с прошлого раза, как он жил; у каждого своё, чтобы дальние не жили все в один шаг
var lived := 1.0 / 60.0  # длина нынешнего его шага: на медленном телефоне и вдали он живёт не каждый шаг физики
var _lived := -1  # в каком кадре жил
var _coast := Vector3.ZERO  # между своими шагами едет с той же скоростью, чтобы движение было ровным
var _ahead := 0.0  # сколько времени уже проехал так
var _span := 1.0 / 60.0  # сколько из нынешнего шага осталось пройти
var _placed := false  # место ему задают другие (палуба, лодка, ноша вдвоём): за ними он поспевает каждый шаг
var _afar := false
var _dodge := 0.0
var _hand := 1.0
var _look_t := 0.0
var _aimed := Vector3.INF  # к какой цели шёл и как близко к ней подходил
var _best := 0.0
var _vain := 0.0
var _mark := Vector3.INF  # откуда за последние секунды так и не ушёл
var _mark_t := 0.0
var _rest := 0.0  # когда снова проверить опору под стоящим
var _trod := 0.0  # сколько прошёл с прошлой отметки на тропе


var snap := false  # только что появился вместо фигурки: сразу в нужной позе, без замаха
var _veiled := false
var _idle_t := 0.0


var _posed_step := 0  # и на каком шаге физики
var _gait := -1.0  # с какой скоростью переставляет ноги между своими шагами; меньше нуля - поза от ног не зависит
var _posed := -1  # в каком кадре вставал в позу


## Далеко, не на глазах и без дела: стоит, сидит или спит. Живёт реже, как и такой же зверь, см. Creature._idles. Попал в кадр - сразу как все.
func _dull() -> bool:
	return _free_now() and Creature.unseen(self)


## Стоит, сидит или спит, и ничего с ним не происходит. Дали дело, заговорили, напали - уже не так, и он живёт с того же шага.
func _free_now() -> bool:
	return brain == null and state in ["idle", "sit", "sleep"] and _steps.is_empty() and _way.is_empty() and alarm.is_empty() and not dead and not _afloat and _angry <= 0.0 and _scare <= 0.0 and _talk <= 0.0 and _leap <= 0.0


## Стоит за делом, где только идёт время: варит, вяжет, кладёт. Рубка, стройка и верёвка на двоих сюда не входят: там бьют и тянут в такт.
func _tied() -> bool:
	if not _on or brain != null or state != "work" or _steps.is_empty() or not _way.is_empty() or not alarm.is_empty() or dead or _afloat or _angry > 0.0 or _scare > 0.0 or _talk > 0.0 or _leap > 0.0:
		return false
	var s: Dictionary = _steps[0]
	return not s.do in Toil.HARD and not s.has("ride") and not s.has("track")


## Через сколько шагов физики решать, что делать. Глазу видны ход и руки, а они и между решениями ровные. В драке и бегстве медлить нельзя.
func _often() -> int:
	if _leap > 0.0 or _angry > 0.0 or _scare > 0.0 or not alarm.is_empty():
		return 1
	if _coast == Vector3.ZERO and velocity.length_squared() > 0.04:
		return 1  # падает, плывёт или скользит вдоль стены: прямо по инерции такой ход не продолжить
	var far := global_position.distance_squared_to(G.player.global_position)
	if far > 16.0 and velocity.length_squared() < 0.01 and is_on_floor() and (_free_now() or _tied()):
		return 6  # десять раз в секунду: стоит или сидит, а дышит, смотрит по сторонам и работает руками он в позе
	return 2 if far < 64.0 and not Creature.unseen(self) else 3


var _quiet := 0.0  # столько времени с прошлого решения можно не спрашивать, не пора ли решать
var _idling := false  # и это потому, что он ничем не занят


## До следующего решения every шагов: чем он занят, далеко ли игрок и видно ли его, заново до тех пор не выясняют.
func _hush(every: int) -> void:
	_quiet = every * Creature.STEP - 0.004
	_idling = every > 3


## Не случилось ли за это время срочного: такое не ждёт, см. _often.
func _still_quiet() -> bool:
	if _placed or boarding != null or _veiled or _thin > 0.0 or _hid_on != null or _drop_v > 0.0 or _coast == Vector3.ZERO and velocity.length_squared() > 0.04:
		return false
	return _free_now() or _tied() if _idling else _leap <= 0.0 and _angry <= 0.0 and _scare <= 0.0 and alarm.is_empty()


var _hop_t := 0.0  # когда снова попробует запрыгнуть
var _spin := 0.0  # на сколько доворачивается за шаг физики


## Поворачивается к _yaw не рывком, а поровну за все шаги до следующего решения.
func _face() -> void:
	var n := 1 if _placed else _often()
	_hush(n)
	var left := absf(angle_difference(rotation.y, _yaw))
	if left < 0.0005:
		_spin = 0.0
		return  # и так смотрит туда
	_spin = left / n if n > 1 else 0.0
	rotation.y = rotate_toward(rotation.y, _yaw, _spin) if n > 1 else _yaw


var _open := false  # луч прямо вперёд ничего не встретил. Где закрыто со всех сторон - в яме, в углу, - обхода нет, но и прямо не чисто
var _tilt := Vector3.ZERO  # наклон ровного пола под ногами; ZERO - ход телом был не чистым, см. _walk_level
var _levels := 0  # сколько раз подряд обошлись без хода телом
var _plain := false  # прошлый ход телом прошёл чисто: по ровному, без стен и без того, что само движется


## Идёт прямо по ровному, и впереди чисто: этот ход можно сделать по полу, не толкаясь телом. Через решение тело проверяет всё равно,
## а луч вперёд идёт своим чередом. Бег, поворот, вода, вещи под ногами, загон и игрок рядом - всегда телом.
func _clear_ahead(f: Vector3, sp: float, d: float) -> bool:
	return sp > 0.0 and sp <= 2.0 and d > 2.5 and _open and _dodge == 0.0 and _hop <= _skin + 0.001 and _low.is_empty() and _wet <= 0.0 and not _afloat and collision_mask == G.SOLID and absf(velocity.y) < 0.8 and Vector2(velocity.x - f.x, velocity.z - f.z).length_squared() < 0.06


## Ход по ровному полу одной пробой, см. Creature.level. false - ничего не сдвинуто, и ход делает тело, как всегда.
func _walk_level(dt: float) -> bool:
	var floor_ := Creature.level(self, _tilt, dt)
	if floor_ == Vector3.ZERO:
		return false
	_tilt = floor_
	return true


## Стоит на ровном полу и никуда не едет: та же проба вместо хода телом. Толкнули, вошло что-то, пол ушёл - false.
func _stands() -> bool:
	if velocity.x * velocity.x + velocity.z * velocity.z > 0.01 or collision_mask != G.SOLID:
		return false
	velocity.x = 0.0
	velocity.z = 0.0
	return _walk_level(0.0)


## Доворот за шаг. Довернулся - дальше не тревожит ни тело, ни кости: каждая запись поворота обходит всё, что на нём висит.
func _turned(by: float) -> float:
	var now := rotation.y
	if absf(angle_difference(now, _yaw)) < 0.0005:
		return 0.0
	rotation.y = rotate_toward(now, _yaw, by)
	return by


## Доля k за один шаг физики - в долю за то время, что прошло с прошлого решения.
func lag(k: float) -> float:
	return 1.0 - pow(1.0 - k, maxf(lived / Creature.STEP, 1.0))


## Какой высоты ступень впереди. Ноль - ступать там не на что: жердь, стена или сосед.
func _ledge(fwd: Vector3) -> float:
	var h := 0.0
	for r: float in [0.38, 0.55, 0.72]:
		var p := global_position + fwd * r
		var g := G.ray(p + Vector3(0, 0.95, 0), p + Vector3(0, 0.05, 0), G.SOLID, [get_rid()])
		if not is_nan(lofty(g)):
			return 0.0  # на мебель и штабель не запрыгивают: обходят
		if not g.is_empty() and (g.normal as Vector3).y > 0.6:
			h = maxf(h, (g.position as Vector3).y - global_position.y)
	return h if h > 0.05 and h < 0.62 else 0.0


const FURNITURE: Array[String] = ["table", "chair", "bench", "bed", "barrel", "chest", "shelf", "workbench", "crate"]


## Мебель это или штабель, на чём стоять не положено: где пол под ней. NAN - пол, земля, настил. h - что нашёл луч.
static func lofty(h: Dictionary) -> float:
	if h.is_empty():
		return NAN
	if h.collider is Wares or h.collider is Beach.Stack or h.collider is SitePile:
		return (h.collider as Node3D).global_position.y
	var p: Build.Piece = G.build.piece_at(h.collider, h.shape)
	return p.xf.origin.y - p.size.y * 0.5 if p and p.item in FURNITURE else NAN


var _perch := 0.0  # сколько уже стоит на мебели
var _perch_t := 0.0


## Оказался на столе, лавке, бочке или в штабеле: появился там, запрыгнул или вытолкнули. Слезает на свободное место рядом.
func _get_off(dt: float) -> void:
	_perch_t -= dt
	if _perch_t > 0.0:
		return
	_perch_t = 0.4
	var p := global_position
	if state in ["sit", "sleep"] or _lying or dead or _afloat or boarding or not alarm.is_empty() or collision_mask == 0 or not _steps.is_empty() and _steps[0].get("high", false) or p.distance_squared_to(G.player.global_position) > 2025.0:
		_perch = 0.0
		return
	var low := lofty(G.ray(p + Vector3(0, 0.45, 0), p - Vector3(0, 0.35, 0), G.LAYER_BUILD))
	if is_nan(low):
		_perch = 0.0
		return
	_perch += 0.4
	if _perch < 1.2:
		return  # переступает по дороге
	_perch = 0.0
	var c := p + Vector3(0, 0.9, 0)
	for k in 8:
		for i in 12:
			var a := i * TAU / 12.0 + _yaw
			var o := Vector3(p.x, low, p.z) + Vector3(cos(a), 0, sin(a)) * (0.5 + k * 0.3)
			var g := G.ray(o + Vector3(0, 0.5, 0), o - Vector3(0, 0.5, 0), G.LAYER_BUILD | G.LAYER_TERRAIN)
			if g.is_empty() or not is_nan(lofty(g)):
				continue
			o.y = (g.position as Vector3).y + 0.03
			if G.water.level(o) > o.y + 0.3 or not fits(o) or not G.ray(c, o + Vector3(0, 0.9, 0), G.LAYER_BUILD).is_empty():
				continue
			velocity = Vector3.ZERO
			if Rim.leap(global_position, o):
				global_position = o
				reset_physics_interpolation()
			else:
				_way = PackedVector3Array([o])
				_exit = true
				_pause = 0.0
			return


## Место ему задают другие, и оно едет: палуба, лодка, ноша вдвоём. Кто сидит на лавке, тот не едет.
func _carried(from: Vector3) -> bool:
	var to := global_position
	var on := craft()
	if from.distance_to(to) > maxf(STRIDE, lived * 10.0) and not newborn() and not _rode(on, to) and not Rim.leap(from, to):
		# Место ему назвали, а он стоит не там: идёт туда сам, через борт или берегом, а не оказывается там разом. Одно правило на все дела.
		global_position = from
		_ridden = null
		if boarding == null:
			Boarding.send(self, to, on if on and Boarding.holds(on, to) else null, hull())
		return true
	_ridden = on
	if on:
		_ridden_at = on.global_transform.affine_inverse() * to
	return global_position.distance_squared_to(from) > 0.0000001


const STRIDE := 2.0  # м за один свой шаг: дальше человека могло только переставить
var _born := Engine.get_physics_frames()
var _ridden: Node3D = null  # на чём ехал прошлым шагом и где на нём сидел
var _ridden_at := Vector3.ZERO


## Только что появился и ещё нигде не стоял: место ему выбирают.
func newborn() -> bool:
	return Engine.get_physics_frames() - _born < 12


## Лодка или судно, при котором он.
func craft() -> Node3D:
	var b: Variant = brain.get("boat") if brain else null
	return b as Node3D if is_instance_valid(b) and b is Node3D else hull()


## Уехал вместе с тем, на чём сидит: сам с места не двигался.
func _rode(on: Node3D, to: Vector3) -> bool:
	return on != null and is_instance_valid(_ridden) and _ridden == on and (on.global_transform.affine_inverse() * to).distance_to(_ridden_at) < 1.5


## Под палубой, куда игрок не заглядывает: не рисуется и не двигает руками, а дело делает по-прежнему.
func veil(on: bool) -> void:
	if on == _veiled:
		return
	_veiled = on
	visible = not on
	snap = not on
	if not on:
		reset_physics_interpolation()


const PROP := 1.0  # м: опора ниже этого - уже не опора
var _air := 0.0  # сколько висит без опоры
var _air_t := 0.0
var _drop_v := 0.0  # падает, м/с
var led := -1000  # в каком шаге физики его последний раз вела дорожка, см. Trip


## Общий закон для всех, кому место задаёт дело, а не собственные ноги: под ногами должна быть опора. Лезет, плывёт, сидит в лодке, стоит
## на палубе, сходне или плоту - она есть. Нет её дольше мгновения - дело место назвало неверно, и человек падает, как упал бы всякий.
func _hangs(dt: float) -> bool:
	_air_t -= dt
	if _air_t > 0.0:
		return false
	_air_t = 0.2
	if _air <= 0.0 and _same_ground(global_position, 1):
		return false
	if _propped():
		_air = 0.0
		return false
	_air += 0.2
	return _air > 0.7


var _spot := Vector3.INF  # где опору уже проверили
var _spot_key := 0
var _spot_n := 0  # сколько раз ещё поверить


## Стоит там же, и под ним ничего не строили, не ломали и не копали: опору, что уже нашли, лучом заново не ищут. Но раз в секунду - всё равно.
## who - кто спрашивает: у ведомых по палубе и у стоящих издали луч разный, и чужой ответ им не годится.
func _same_ground(p: Vector3, who: int) -> bool:
	var key := who
	for y: float in [0.2, -0.8]:
		var r: Variant = G.build._regions.get(Build.region_of(p + Vector3(0, y, 0)))
		if r != null:
			key = key * 1009 + int(r.walls) * 31 + (r.bodies as Array).size() * 2 + int(r.live)
	key = key * 4099 + roundi(G.world.surface(p.x, p.z, p.y + 0.5) * 50.0)
	if key == _spot_key and _spot_n > 0 and p.distance_squared_to(_spot) < 0.0004:
		_spot_n -= 1
		return true
	_spot = p
	_spot_key = key
	_spot_n = 4
	return false


func _propped() -> bool:
	var p := global_position
	if dead or tied or hover > 0.0 or _lying or _afloat or _swim > 0.05 or _veiled or not visible or not is_inside_tree() or newborn():
		return true
	if p.distance_squared_to(G.player.global_position) > 14400.0 or not G.terrain.loaded(p):
		return true  # издали опор ещё нет, и мерить не по чему
	if not _steps.is_empty() and (_steps[0].get("high", false) or _steps[0].has("rising")) or brain and brain.task == "nail":
		return true  # на лесах, на качелях у борта
	if brain is Mate and (brain as Mate).high.has("way"):
		return true  # спускается с лесов или выходит из корпуса по приставной лестнице: под ногами перекладины, а не пол
	if Engine.get_physics_frames() - led < 40 and not G.build.structure.near(p + Vector3(0, 0.6, 0), 1.8).is_empty():
		return true  # ведут по дорожке у дома: по лестнице, стремянке и лесам. Дом рухнул - опоры нет, как у всех
	var dory: Variant = get_meta("dory") if has_meta("dory") else null  # запасное null движок за запасное не считает и пишет ошибку
	if is_instance_valid(dory) and (dory as Node3D).global_position.distance_to(p) < 1.5:
		return true  # в шлюпке, на которой возит груз: тела у неё нет
	if brain is Mate and is_instance_valid((brain as Mate).ship):
		return true  # на реях и вантах своя опора, см. Rig
	if G.world.top(p.x, p.z) > p.y - PROP or Dockside.pave(p) > p.y - PROP:
		return true
	var l := G.water.level(p)
	if l > p.y - 0.3:
		return true
	var on := craft()
	if on and not on is Vehicle and on.is_inside_tree() and Boarding.holds(on, p) and absf((on.global_transform.affine_inverse() * p).y) < 1.6:
		return true  # в своей лодке: дно у неё нарисовано, а тела нет
	if boarding and is_instance_valid(boarding.craft) and boarding.craft.is_inside_tree():
		# Выходит из лодки: тела у неё нет, а она под ним. С её борта на борт судна - один шаг.
		var a := boarding.craft.global_transform.affine_inverse() * p
		var s := Boarding.box(boarding.craft, a.z)
		if absf(a.x) < float(s[0]) + 0.7 and absf(a.z) < float(s[1]) + 0.7 and a.y > -0.6 and a.y < 1.6:
			return true
	var climbs := boarding != null and (boarding.rising or boarding._task == "climb") or brain and brain.task == "climb" or state == "work" and toil() == "climb"
	var hull_ := Dockside.hull_at(p, 1.2 if climbs else 0.3)
	if hull_:
		if climbs:
			return true  # лезет по борту или по трапу
		var a := hull_.global_transform.affine_inverse() * p
		for f: Dictionary in Berth.levels(hull_):
			var w: Array = f.wide.get(floori(a.z / 0.25), [])
			if not w.is_empty() and a.x > float(w[0]) - 0.4 and a.x < float(w[1]) + 0.4 and a.y > float(f.y) - 0.4 and a.y < float(f.y) + PROP:
				return true
		if hull_.parts.any(func(q: Build.Piece) -> bool: return q.item == "mast" and Geometry3D.get_closest_point_to_segment(a, q.xf * Vector3(-q.size.x * 0.5, 0, 0), q.xf * Vector3(q.size.x * 0.5, 0, 0)).distance_to(a) < 1.6):
			return true  # на мачте или рее
	# Через борт и с доски на доску шагают над щелью: опора рядом тоже опора.
	var near := 0.7 if boarding != null or not _steps.is_empty() and _steps[0].has("ride") else 0.0
	for d: Vector3 in [Vector3.ZERO] if near <= 0.0 else [Vector3.ZERO, Vector3(near, 0, 0), Vector3(-near, 0, 0), Vector3(0, 0, near), Vector3(0, 0, -near)]:
		if not G.ray(p + d + Vector3(0, 0.6, 0), p + d - Vector3(0, PROP, 0), G.SOLID | G.LAYER_WARD, [get_rid()] as Array[RID]).is_empty():
			return true
	if climbs:
		return not G.build.structure.near(p, 1.4).is_empty()
	return false


## Падает: на землю - встаёт и живёт дальше, в воду - всплывает и плывёт. Кто был при лодке или судне - к берегу, как любой упавший за борт.
func _plunge(dt: float) -> void:
	_drop_v = minf(_drop_v + 13.0 * dt, 14.0)
	velocity = Vector3.ZERO
	var p := global_position
	var y := p.y - _drop_v * dt
	var h := G.ray(p + Vector3(0, 0.3, 0), Vector3(p.x, y, p.z), G.SOLID, [get_rid()] as Array[RID])
	var floor_ := maxf((h.position as Vector3).y if not h.is_empty() else -INF, G.world.surface(p.x, p.z, p.y + 0.5))
	var l := G.water.level(p)
	state = "idle"
	if l > -900.0 and l - floor_ > SWIM and y < l - DRAFT * 0.5:
		global_position.y = y
		_drop_v = 0.0
		_air = 0.0
		if not Boarding.hidden(p):
			Fx.splash(Vector3(p.x, l, p.z), 1.2)
			G.snd.any("splash", 3, p, -2.0)
		collision_layer = G.LAYER_BODY
		if brain and craft():
			Raid.overboard(self, null)
	elif y <= floor_:
		global_position.y = floor_ + 0.02
		_drop_v = 0.0
		_air = 0.0
		collision_layer = G.LAYER_BODY
	else:
		global_position.y = y
	_face()
	_animate(dt, 0.0, p.distance_to(G.player.global_position))


var _hid_on: Vehicle = null  # судно, которого ещё не видно: и он с ним, а не в пустоте над водой
var _hid_at := Vector3.ZERO
var _unshown := false  # служит на судне, которого ещё не видно
var _hull_t := 0


## Одно правило на всех, кто при судне, чем бы ни был занят: пока судна не видно - только вошло в мир или меняет вид, - его людей не видно
## тоже. Каждый держится своего места в осях судна и ничего не делает, а показалось судно - живёт дальше с того же места.
func _waits_hull() -> bool:
	if _hid_on == null:
		if brain == null and boarding == null:
			return false
		var now := Engine.get_physics_frames()
		if now < _hull_t:
			return false
		var s := hull()
		if s == null or not s.bare():
			_hull_t = now + 8 if s else now + 20
			if _unshown:
				_unshown = false
				visible = not _veiled
				snap = true
			return false
		if G.flat(s.global_position).distance_to(G.flat(global_position)) > s._len * 0.5 + s._wide + 4.0:
			return false  # на берегу или в пути: своя опора у него есть
		if brain and brain.get("ship") == s and boarding == null:
			visible = false  # палуба уже есть, её только не видно: службу несёт, и к показу судна все на своих местах
			_unshown = true
			return false
		_hid_on = s
		_hid_at = s.global_transform.affine_inverse() * global_position
	elif not is_instance_valid(_hid_on) or _hid_on.lost or not _hid_on.bare():
		_hid_on = null
		visible = not _veiled
		snap = true
		reset_physics_interpolation()
		return false
	visible = false
	_coast = Vector3.ZERO
	velocity = Vector3.ZERO
	global_position = _hid_on.global_transform * _hid_at
	return true


## Судно, при котором он состоит: команда, гребец его шлюпки, перелезающий через борт. null - береговой.
func hull() -> Vehicle:
	if boarding and is_instance_valid(boarding.base) and boarding.base is Vehicle:
		return boarding.base as Vehicle
	if brain == null:
		return null
	for k: String in ["ship", "deck"]:
		var s: Variant = brain.get(k)
		if is_instance_valid(s) and s is Vehicle:
			return s as Vehicle
	var b: Variant = brain.get("boat")
	if is_instance_valid(b) and b is Node3D:
		var s: Variant = (b as Node3D).get("ship")
		if is_instance_valid(s) and s is Vehicle:
			return s as Vehicle
	return null


var boarding: Boarding = null  # перебирается через борт
## Верх земли, на которой стоял бы тот, чьи ноги на высоте y. Сами ноги уже в толще - верх той земли, что над ними.
static func _soil(x: float, z: float, y: float) -> float:
	var up := y + 1.2
	if G.world.density(Vector3(x, y + 0.3, z)) > 0.0:
		up = y + 0.3
		for i in 60:
			up += 0.25
			if G.world.density(Vector3(x, up, z)) <= 0.0:
				break
	return G.world.surface(x, z, up)


var _thin := 0.0  # с: столько не доверяет сетке земли


## Издали подошёл близко: есть ли под ногами на что встать. Вдали он шёл по высоте рельефа, а сетка земли чуть иная - ставим на неё.
func _landed() -> bool:
	var p := global_position
	if absf(G.world.top(p.x, p.z) - p.y) > 1.2:
		return true  # на палубе, на полу или на мостках: рельеф ни при чём
	var g := G.ray(p + Vector3(0, 1.2, 0), p - Vector3(0, 1.6, 0), G.SOLID, [get_rid()])
	if g.is_empty():
		return false
	velocity = Vector3.ZERO
	global_position.y = maxf(p.y, (g.position as Vector3).y + 0.05)
	return true


var _deck_of: Vehicle = null  # на чьей палубе стоит
var _deck_at := 0


## Место на палубе ему задано. Тело матроса судну не упор: иначе команда у борта держит собственное судно на месте.
func ride(v: Vehicle) -> void:
	_deck_at = Engine.get_physics_frames()
	if is_instance_valid(_deck_of) and _deck_of == v:
		return
	_ashore()
	_deck_of = v
	add_collision_exception_with(v)


func _ashore() -> void:
	if is_instance_valid(_deck_of):
		remove_collision_exception_with(_deck_of)
	_deck_of = null


static var _us_at := -1  # в каком кадре
static var _us := 0  # сколько мкс уже заняли шаги всех людей
static var _road_us := 0  # и сколько из них - сборы в дорогу


func _physics_process(dt: float) -> void:
	if _us_at != Engine.get_process_frames():
		_us_at = Engine.get_process_frames()
		_us = 0
		_road_us = 0
	var at := Time.get_ticks_usec()
	if not Laps.on:
		_each_step(dt)
		_us += Time.get_ticks_usec() - at
		if G.game.auto and Time.get_ticks_usec() - at > 120000:
			print("    долгий шаг человека: %d мс, %s, %s, %s" % [(Time.get_ticks_usec() - at) / 1000, (brain as Mate).m.job if brain is Mate else "", state, _steps.map(func(e: Dictionary) -> String: return e.do)])
		return
	var since := Laps.open()
	_each_step(dt)
	_us += Time.get_ticks_usec() - at
	Laps.shut(&"шаг людей", since)
	if Laps.on:
		# Кто сколько стоит: по тому, чем он сейчас занят. В счёт частей эти строки не идут.
		var who := "%s %s%s" % ["ближе" if not _afar else "дальше", state, " с волей: " + str(brain.task) if brain else " за делом: " + str(_steps[0].do) if not _steps.is_empty() else ""]
		Laps.shut(StringName("шаг людей: кто: " + who), since)
	if Laps.open() - since > 1500:
		Laps.made(StringName("долгий шаг: %s, %s, %s, путь %d из %d" % [(brain.get_script() as Script).resource_path.get_file() + " " + str(brain.task) if brain else "сам", state, str(_steps[0].do) if not _steps.is_empty() else "без дела", _path.size(), _asked]))


func _each_step(dt: float) -> void:
	if _lived == Engine.get_process_frames() and _acc + dt <= 3.0 * Creature.STEP - 0.004 and not _placed and boarding == null and not _veiled and _thin <= 0.0:
		# В этом кадре уже жил, а шагов физики в нём несколько: только едет дальше. Расспрашивать его заново незачем, см. Creature.due.
		var rolls := Laps.open()
		_acc += dt
		if _coast != Vector3.ZERO:
			global_position += _coast * dt
			_ahead += dt
		if _spin > 0.0:
			_spin = _turned(_spin)
		Laps.shut(&"шаг людей: между решениями", rolls)
		return
	if _acc + dt <= _quiet and _still_quiet():
		# Решать рано, и ничего срочного: едет дальше, как решил, а руки и ноги идут своим чередом.
		var rolls := Laps.open()
		_acc += dt
		if _coast != Vector3.ZERO:
			global_position += _coast * dt
			_ahead += dt
		if _spin > 0.0:
			_spin = _turned(_spin)
		Laps.shut(&"шаг людей: между решениями", rolls)
		if not _afar and _gait >= 0.0:
			_animate(dt, _gait, global_position.distance_to(G.player.global_position))
		return
	if brain and brain.done and boarding == null and not dead and brain == _spent:
		# Отпустили со стороны, а свою волю он в этот шаг не спросит: сидит в лодке, где земля не построена, ждёт корпуса или опоры.
		if _veiled:
			veil(false)
		_free_will()
		if is_queued_for_deletion():
			return
	_spent = brain if brain and brain.done else null
	if _waits_hull():
		return
	if _drop_v > 0.0:
		_plunge(dt)
		return
	var hangs := false
	if _placed or boarding != null:
		var held_ := Laps.open()
		hangs = _hangs(dt)
		Laps.shut(&"шаг людей: опора", held_)
	if hangs:
		_drop_v = 0.5
		boarding = null
		_drop_steps()
		if brain is Mate and (brain as Mate).trip:
			(brain as Mate).trip.drop(self)  # иначе с земли шёл бы той же дорожкой снова по воздуху
			(brain as Mate).trip = null
		_get_up()
		return
	if _deck_of != null and Engine.get_physics_frames() - _deck_at > 90:
		_ashore()  # сошёл на берег: борт для него снова стена
	if boarding:
		var b := boarding
		var on := not dead and b.step(self, dt)
		rotation.y = _yaw
		_animate(dt, b.sp, global_position.distance_to(G.player.global_position))
		if not on and boarding == b:
			boarding = null
			b.finish()
		return
	if _veiled:
		if brain is Mate and (brain as Mate).riding():
			_idle_t += dt
			if (Engine.get_physics_frames() + get_instance_id()) % 8 != 0:
				return
			dt = _idle_t
			_idle_t = 0.0
			brain.drive(self, dt)
			rotation.y = _yaw
			if brain.done:
				veil(false)
				_free_will()
			return
		veil(false)
	var off := global_position.distance_squared_to(G.player.global_position) > Creature.FAR_OFF * Creature.FAR_OFF
	if not off and _afar and not _landed():
		off = true  # сетки земли под ним ещё нет: идёт по высотам, иначе провалится
	if _thin > 0.0:
		_thin -= dt
		off = true
	_afar = off
	_acc += dt
	var every := (Creature.SPARE * 3 if _dull() else 3) if off else _often()
	# Решают в разных кадрах, но бывает, что сошлись многие: опоздавшие ещё шаг-два идут, как шли.
	if not _placed and (not Creature.due(_acc, _lived, every) or every > 1 and _us > G.us(9000) and _acc < (every + 2) * Creature.STEP - 0.004):
		_hush(every)
		var rolls := Laps.open()
		if _coast != Vector3.ZERO:
			global_position += _coast * dt
			_ahead += dt
		if _spin > 0.0:
			_spin = _turned(_spin)
		Laps.shut(&"шаг людей: между решениями", rolls)
		if not off and _gait >= 0.0:
			_animate(dt, _gait, global_position.distance_to(G.player.global_position))  # руки и ноги - каждый кадр
		return
	var part := Laps.open()
	dt = _acc
	_acc = 0.0
	_quiet = 0.0
	_span = maxf(dt - _ahead, 0.001)
	var ran := _coast.length() * _ahead
	_ahead = 0.0
	_coast = Vector3.ZERO
	_lived = Engine.get_process_frames()
	lived = dt
	var on_deck := _placed
	_placed = false
	_gait = -1.0
	_spin = 0.0
	var from := global_position
	if hover > 0.0:
		# Стоит на мостовой, а её плит ещё нет: мир только собирается. Ждёт, а не проваливается на дно под набережной.
		hover -= dt
		# А кто появился на судне, у того опора уже есть - палуба: ждать ему нечего, у него вахта, вёдра и течи.
		if G.ray(global_position + Vector3(0, 0.5, 0), global_position - Vector3(0, 1.2, 0), G.LAYER_BUILD).is_empty() and G.ray(global_position + Vector3(0, 1.0, 0), global_position - Vector3(0, 7.0, 0), G.LAYER_VEHICLE).is_empty():
			return
		hover = 0.0
	var raw: bool = not G.terrain.loaded(global_position)
	if raw and (G.sky.hour() > 21.9 or G.sky.hour() < 5.8) and brain == null and _steps.is_empty() and not dead and alarm.is_empty() and boarding == null and _deck_of == null and global_position.distance_squared_to(G.player.global_position) < 2500.0:
		if state != "sleep" and _next_load(dt):
			return  # стройка на краю построенной земли: положил - и тут же за следующей, а не через костёр
		if state != "sleep":
			_t += dt  # своё время распорядок отсчитает сам
		# Построенная земля кончается в 32 м от игрока, а дом бывает сразу за краем. Ночью идёт к постели и там, по высотам рельефа:
		# иначе вставал на самом краю и стоял до утра в четырёх шагах от постели. Днём за край без дела не ходят: пирсов и цоколей там ещё нет.
		raw = false
		off = true
		_afar = true
	if raw:
		_reveal()
		if not _way.is_empty():
			# Дома, к чьей двери шёл, здесь ещё нет. Иначе на краю построенной земли его водило бы туда-сюда: дорожкой к двери, делом обратно.
			_way.clear()
			_exit = false
			_shut()
		if brain:
			# Земля здесь ещё не построена, но путь известен: идёт по высоте рельефа.
			var o := _will(dt)
			if o[0] == Vector3.INF:
				_placed = _carried(from)
				return  # везут или ведут по палубе
			_yaw = Creature.glide(self, (o[0] as Vector3).normalized(), _wade(o[1], dt), _yaw, dt, DRAFT * scale.y)
			state = "walk" if float(o[1]) > 0.0 else state
			if brain.done:
				_free_will()
		elif not _steps.is_empty() and not dead and _crew_ok():
			# Артель у воды, а человек ещё у кучи: поручение несёт и там, где земля не построена.
			var to := _follow(dt)
			if to != Vector3.INF:
				_yaw = Creature.glide(self, to.normalized(), _wade(1.25 if _load.visible else 1.6, dt) if to != Vector3.ZERO else 0.0, _yaw, dt, DRAFT * scale.y)
		elif not dead and _steps.is_empty() and state != "sleep" and _next_load(dt):
			pass  # стройка на краю построенной земли: положил - и тут же за следующей, а не через костёр
		elif not dead and _steps.is_empty() and state != "sleep" and village.has("fire") and G.flat((village.fire as Vector3) - global_position).length() > 30.0:
			# Дело в лесу кончилось, а земля тут ещё не построена: идёт домой, а не стоит столбом, пока не подойдёт игрок.
			var home_ := _over_land(village.fire, dt)
			if home_ != global_position:
				state = "walk"
				_yaw = Creature.glide(self, ((home_ - global_position) * Vector3(1, 0, 1)).normalized(), _wade(1.45, dt), _yaw, dt, DRAFT * scale.y)
		return
	_t -= dt
	if collision_mask == 0 and not brain is Tavern.Guest:
		collision_mask = G.SOLID  # встал из-за стола
	var free := Creature._unstick(self) if _way.is_empty() else Vector3.INF
	if free != Vector3.INF:
		velocity = Vector3.ZERO
		if dead or Rim.leap(global_position, free):
			global_position = free
		else:
			_way = PackedVector3Array([free])  # из земли выбирается ногами
			_gate = {}
			_exit = true
			_pause = 0.0
	if _way.is_empty():
		_get_off(dt)
	if _bench and not _on:
		_bench = false
		Toil.clear(self)
	if _laid and not _on:
		_take_up()
	_bite -= dt
	_angry = maxf(0.0, _angry - dt)
	_talk = maxf(0.0, _talk - dt)
	if _talk <= 0.0:
		_stand = Vector3.INF
	_wave = maxf(0.0, _wave - dt)
	if _meet > 0.0:
		_meet -= dt  # здороваются раз: пока игрок рядом, второй раз не машут
	var dir := Vector3.ZERO
	var sp := 0.0
	var p := G.player
	var d := global_position.distance_to(p.global_position)
	if d < 14.0 and _meet > 5.0:
		_meet = maxf(_meet, 25.0)
	if d < 1.2 and state != "sleep":
		_off_eyes(dt)
	if not _held or not _way.is_empty():
		_ajar_t = 0.0
	else:
		_ajar_t += dt
		if _ajar_t > 1.2:
			_shut()
	_toward(dt)
	part = Laps.cut(&"шаг людей: начало решения", part)
	if not _way.is_empty():
		if (brain == null or _exit) and not dead:
			_tread(dt, d)
			return
		_way.clear()
	if not alarm.is_empty():
		var o := G.folk.defend.drive(self, dt)
		dir = o[0]
		sp = o[1]
		if dir == Vector3.INF:
			_placed = _carried(from)
			_face()
			_animate(dt, maxf(stroll, _riding(sp)), d)
			return
		if brain:
			brain.bound = Vector3.INF
	elif _leap > 0.0:
		_leap -= dt
		dir = _leap_to * 4.0
		sp = 3.8
		state = "walk"
	elif _talk > 0.0:
		dir = p.global_position - global_position
		_yaw = lerp_angle(_yaw, atan2(-dir.x, -dir.z), dt * 5.0)
		dir = Vector3.ZERO
		if _aboard_still(on_deck):
			_face()
			_animate(dt, 0.0, d)
			return
	elif brain:
		_angry = 0.0
		var o := _will(dt)
		dir = o[0]
		sp = o[1]
		if dir == Vector3.INF:
			# Сидит в лодке, идёт по сходням или по палубе, несёт вдвоём: место ему уже задано.
			_placed = _carried(from)
			_face()
			_animate(dt, maxf(stroll, _riding(sp)), d)
			if brain and brain.done:
				_free_will()
			return
		if brain is Mate and (brain as Mate).riding():
			_placed = _carried(from)
			_face()
			if state == "sleep":
				if not _lying:
					_lying = true
					_flat_out()
				return
			if _lying:
				_get_up()
			_animate(dt, (brain as Mate).stride, d)
			return
		if brain is Mate:
			state = "work" if brain.task != "" and sp <= 0.0 else state
		elif state != "sit" or sp > 0.0:
			state = "work" if (brain.task != "" or _on and not _steps.is_empty()) and sp <= 0.0 else "walk" if sp > 0.0 else state if state in ["sit", "sleep"] else "idle"
		if brain.done:
			_free_will()
			if is_queued_for_deletion():
				return
	elif _angry > 0.0:
		dir = (p.global_position - global_position) * Vector3(1, 0, 1)
		sp = 5.0 if dir.length() > 1.5 else 0.0
		if role == "farmer" or woman:
			dir = -dir
			sp = 4.4
		elif d < 1.9 and _bite < 0.0:
			_bite = 1.2
			_work = 0.0
			p.hurt(10.0, Lang.t("побили жители"))
	elif _scare > 0.0:
		_scare -= dt
		dir = (_goal - global_position) * Vector3(1, 0, 1)
		sp = 4.6 if dir.length() > 1.0 else 0.0
		state = "walk"
	elif not _steps.is_empty() and _crew_ok():
		dir = _follow(dt)
		if dir == Vector3.INF:
			_placed = _carried(from)
			_face()
			_animate(dt, _riding(0.0), d)
			return
		sp = (1.25 if _load.visible else 3.3 if not _steps.is_empty() and (_steps[0].has("track") and dir.length() > 15.0 or _steps[0].get("haste", false) and dir.length() > 1.5) else 1.6) if dir != Vector3.ZERO else 0.0
	else:
		_plan()
		dir = (_goal - global_position) * Vector3(1, 0, 1)
		if state == "walk" and dir.length() < 3.0 and _stuck > 0.8:
			_stuck = 0.0
			_arrive()  # к самому месту не подойти: обломки
		if state == "walk" and dir.length() > 0.7:
			sp = 1.45 if not kid else 3.2
		elif state == "walk":
			_arrive()
		if d < 6.0 and _meet <= 0.0 and int(village.rep) > -20 and state in ["idle", "walk"] and not Chase.open(self, p.global_position):
			_meet = 2.0  # за стеной его не видно: махать некому
		if d < 6.0 and _meet <= 0.0 and int(village.rep) > -20 and state in ["idle", "walk"]:
			_meet = 60.0
			if not G.folk.grudge.scowl(self):
				_wave = 1.6
				G.snd.say(self, "hi", -5.0)
			_yaw = atan2(-(p.global_position.x - global_position.x), -(p.global_position.z - global_position.z))
	part = Laps.cut(&"шаг людей: разум", part)
	if state == "sleep":
		if not _lying:
			if brain == null and _to_bed(d):
				return
			_lie_down()
		var tm := Time.get_ticks_msec() * 0.001 + float(seed_v % 50)
		visible = not _indoors or d < 16.0  # спит под крышей: издали его всё равно не видно
		_sk.near(d, 11.0)
		if d < 40.0 and not Creature.unseen(self):
			_pose("chest", Vector3(sin(tm * 1.3) * 0.02, 0, 0), 0.2)
		return
	if _lying:
		_get_up()
	if not dir.is_finite():
		dir = Vector3.ZERO  # цели нет: лучше постоять, чем уйти в никуда
		sp = 0.0
	if sp > 0.0 and brain == null:
		dir = _doorway(dir)
		if not _way.is_empty():
			return
		dir = _bypass(dir, dt)
		if not _way.is_empty():
			return
		if dir == Vector3.ZERO:
			sp = 0.0
	elif sp > 0.0:
		if brain.bound != Vector3.INF:
			var by := _over_land(brain.bound, dt)
			if by != brain.bound:
				dir = (by - global_position) * Vector3(1, 0, 1)
		var go := _bypass(_whither(dir), dt)
		if not _way.is_empty():
			return
		dir = go if go != Vector3.ZERO else dir
		_balk(true, dt)
		if _queued and _press <= 0.0:
			sp = 0.0
	if sp <= 0.0 and not _queued:
		_balk(false, dt)
	elif brain == null:
		_balk(true, dt)
	var aside := Vector3.ZERO
	var lap := Laps.cut(&"шаг людей: куда ступить", part)
	if d < (ROUND_FROM if sp > 0.0 else 3.4) and not off:
		var g := _give_way(dir, sp)
		dir = g[0]
		sp = g[1]
		aside = g[2]
	if not off:
		var e := _elbow(dt, 0.18, sp > 0.0)
		if e != Vector3.ZERO:
			if sp > 0.0:
				if aside == Vector3.ZERO:
					var j := _jostle(dir, sp, e)
					dir = j[0]
					sp = j[1]
			elif not (state in ["sit", "sleep"]) and (not _on or _steps.is_empty() or not (_steps[0].do in Toil.HARD or _steps[0].do in ["lift", "drop"]) or e.length() > 0.55):
				# Занятого делом с места не сталкивают, разве что другой встал прямо в него.
				dir = e
				sp = 0.8
				aside = e.normalized()
			elif _on_lap(e):
				state = "idle"
				dir = e
				sp = 0.8
				aside = e.normalized()
	Laps.shut(&"шаг людей: соседи", lap)
	part = Laps.open()
	sp = _wade(sp, dt)
	var bent := sp > 0.0  # есть куда идти, даже если дальше его остановят край или сосед
	if sp > 0.0:
		dir = _brink(dir, dt)
		if dir == Vector3.ZERO:
			sp = 0.0
	if _afloat and not off and _pier_up(dt):
		return
	part = Laps.cut(&"шаг людей: вода и край", part)
	if off:
		_rest = 0.0  # подойдут ближе - опору проверит сразу, а не поверит той, что была до дальнего хода
		var lift := _rise if global_position.is_equal_approx(_rose_at) else 0.0
		global_position.y -= lift
		if sp <= 0.0 and d < 70.0 and (not (state in ["sit", "sleep"]) or _on_lap(_elbow(dt, 0.8))):
			# Издали тоже видно, когда двое стоят в одной точке.
			var e := _elbow(dt, 0.8)
			if e != Vector3.ZERO:
				var p2 := global_position + e * 0.8 * dt
				var wl := G.water.level(global_position)
				if wl > -900.0 and not _afloat and global_position.y > wl + 0.15 and not _footed(p2 + e.normalized() * 0.3, global_position.y, wl):
					p2 = global_position  # с пирса в воду не выталкивают
				global_position = Vector3(p2.x, maxf(G.world.surface(p2.x, p2.z, p2.y + 1.0), Dockside.pave(p2) if p2.y > Dockside.pave(p2) - Dockside.UNDER else -INF) if _gate.is_empty() or not Doorway.inside(_gate, p2) else p2.y, p2.z)
		var y := global_position.y
		var up := not _gate.is_empty() and _gate_home == home and Doorway.inside(_gate, global_position)
		if sp > 0.0 and not up and d < 70.0 and _level < -900.0:
			# И двое на ходу не идут друг в друге: издали это тоже видно. На пирсе и в воде вбок не берут.
			var e := _elbow(dt, 0.4, true)
			if e != Vector3.ZERO:
				var j := _jostle(dir, sp, e)
				dir = j[0]
				sp = j[1]
		if sp > 0.0 and not up and d < 70.0:
			dir = _past_pens(dir)  # и издали загон обходят, а не идут сквозь жерди
			collision_mask = G.SOLID
		_scale_t -= dt
		if sp > 0.0 and not up and d < 48.0 and _scale_t <= 0.0:
			dir = _feel(dir, dt)
		var foot_ := global_position
		_yaw = Creature.glide(self, dir.normalized(), sp, _yaw, dt, DRAFT * scale.y)
		if global_position.y > foot_.y + 0.001 and G.flat(global_position - foot_).length() < 0.001:
			# Лезет по сваям или на уступ: на месте, но не стоит. Его тут же опускало обратно в воду, как потерявшего опору, а луч отворачивал от
			# пирса, на который он лез, - и он перебирал ногами у свай часами.
			_scale_t = 0.3
			_rose_at = Vector3.INF
			_rise = 0.0
			_rise_to = 0.0
		if up:
			global_position.y = y + lift  # под ногами пол, а не земля под домом
			_thing_t -= dt
			if d < 48.0 and _thing_t <= 0.0:
				# Вошёл издали по земле, а в доме пол выше неё: встаёт на пол.
				var deck_ := G.ray(global_position + Vector3(0, 0.75, 0), global_position - Vector3(0, 0.2, 0), G.LAYER_BUILD)
				if not deck_.is_empty() and is_nan(lofty(deck_)):
					var over_ := (deck_.position as Vector3).y + Boarding.skin(deck_) - global_position.y
					if over_ > 0.02 and over_ <= STEP:
						global_position.y += over_
				# И дома издали не ходят сквозь стол и лавку: боком мимо.
				var at_ := global_position
				var h := G.ray(at_ + Vector3(0, 1.1, 0), at_ + Vector3(0, 0.12, 0), G.LAYER_BUILD)
				_thing_t = 0.0 if not is_nan(lofty(h)) else 0.15
				if _thing_t == 0.0 and state == "walk":
					_shed(at_, h, dt)
				elif _thing_t == 0.0 and not state in ["sit", "sleep"]:
					_beside_thing(at_)
		else:
			part = Laps.cut(&"шаг людей: дальний ход", part)
			if _rose_at != Vector3.INF or _scale_t < 0.3:  # пока лезет, стена под руками - опора: его выталкивало от неё обратно в воду
				_stand_up(dt, d, lift)
			Laps.shut(&"шаг людей: опора", part)
		_mired(bent and not up, dir, sp, dt)
		_animate(dt, sp, d)
		return
	_hop_t -= dt
	_rest -= dt
	if Creature.rests(self, sp, _rest):
		_face()
		if _hop > 0.0:
			_over(dt, 0.0, d)
		_animate(dt, 0.0, d)
		return
	if sp > 0.0 and aside == Vector3.ZERO:
		dir = _past_pens(dir)
		var q := dir.normalized().rotated(Vector3.UP, _dodge)
		_look_t -= dt
		_open = _open and _look_t > 0.0
		var c := global_position + Vector3(0, 0.6, 0)
		for a: float in [] if _look_t > 0.0 else ([0.0, 0.6, 1.2, 1.9, -0.6, -1.2, -1.9] if _hand > 0.0 else [0.0, -0.6, -1.2, -1.9, 0.6, 1.2, 1.9]):
			_look_t = 0.12
			var w := dir.normalized().rotated(Vector3.UP, a)
			# Уже обходит - на прямую возвращается, когда она открыта с запасом: иначе у края преграды рыскал туда-сюда.
			if G.ray(c, c + w * (1.7 if a == 0.0 and _dodge != 0.0 and dir.length() > 1.8 else 1.1), collision_mask, [get_rid()]).is_empty():
				q = w
				_dodge = a
				_open = a == 0.0
				# Обходит с одной стороны, а не мечется: сторона держится, пока путь прямо закрыт.
				if a != 0.0:
					_hand = signf(a)
				break
		_yaw = lerp_angle(_yaw, atan2(-q.x, -q.z), 1.0 - exp(-dt * 7.0))
	else:
		_open = false
	var f := Vector3(-sin(_yaw), 0, -cos(_yaw)) * sp if aside == Vector3.ZERO else aside * sp
	velocity = Vector3(lerpf(velocity.x, f.x, dt * 8.0), velocity.y - 13.0 * dt, lerpf(velocity.z, f.z, dt * 8.0))
	if _afloat:
		velocity.y = clampf((_wet - DRAFT * scale.y) * 5.0, -1.5, 2.2)
	_rest = 0.2 if d < 12.0 else 0.6  # стоящему поодаль опору проверяем реже
	var was := global_position
	part = Laps.cut(&"шаг людей: обход лучами", part)
	var led := false
	var clear := _tilt != Vector3.ZERO and aside == Vector3.ZERO and _clear_ahead(f, sp, d)
	if clear and _plain:
		_plain = false  # следующее решение снова проверит преграды
		velocity.y = 0.0
		global_position += Vector3(velocity.x, -(_tilt.x * velocity.x + _tilt.z * velocity.z) / _tilt.y, velocity.z) * _span
	elif sp <= 0.0 and _tilt != Vector3.ZERO and _levels < 12 and aside == Vector3.ZERO and not _afloat and _stands():
		_levels += 1  # стоит, где стоял: ничто в него не вошло, и пол на месте
	elif clear and _levels < 12 and _walk_level(_span):
		_levels += 1  # а раз в пару секунд всё равно идёт телом
		_plain = true
	else:
		led = Creature.slide(self, _span)
		# Проба была и не прошла - место неровное или тесное: следующие четыре хода её не повторяют, иначе платили бы за оба.
		_levels = 12 + 4 if clear and _levels < 12 else 0 if _levels <= 12 else _levels - 1
		_plain = not led and sp > 0.0 and is_on_floor() and not is_on_wall() and get_floor_normal().y > 0.985
		_tilt = get_floor_normal() if _plain or not led and sp <= 0.0 and is_on_floor() and not is_on_wall() and get_floor_normal().y > 0.985 else Vector3.ZERO
	part = Laps.cut(&"шаг людей: ход", part)
	if sp > 0.0 and is_on_wall() and _scale_up():
		return
	var gone := was.distance_to(global_position) + ran
	if is_on_floor() and not is_on_wall() and sp > 0.0:
		_coast = Creature.coast(self, global_position - was, _span, INF if led else maxf(sp, G.flat(velocity).length()), _tilt)
	_face()
	if (global_position.y < was.y - 0.05 or velocity.y < -2.5) and not is_on_floor():
		# Считают от того места, где он был до шага: после загрузки один шаг бывает длинным, и за него уходил в землю на три метра.
		var y := _soil(global_position.x, global_position.z, was.y)
		if global_position.y < y - 0.2 and G.world.density(global_position + Vector3(0, 0.1, 0)) > 0.0:
			# Земля здесь есть, а сетки под ногами ещё нет: дальше идёт по высотам, а не падает сквозь неё.
			global_position.y = y + 0.03
			velocity = Vector3.ZERO
			_thin = 5.0
	if is_on_wall() and sp > 0.0 and gone < sp * dt * 0.5 and (is_on_floor() or _afloat):  # задел боком, но идёт - прыгать незачем
		# Запрыгивает только на ступень или цоколь. Раньше прыгал у любой стены - и забирался внутрь недостроенного сруба.
		var fwd := Vector3(-sin(_yaw), 0, -cos(_yaw))
		if _afloat and not Creature.bank(global_position, fwd, _wet):
			velocity.y = 1.1  # камень под водой: проплывает поверху
		elif _hop_t <= 0.0:
			_hop_t = 2.0  # не вышло с одного раза - не скачет на месте
			# Наверху должно быть место всему телу: луч проходит и между жердями забора.
			var h := _ledge(fwd)
			if h > 0.0 and Person.fits(global_position + fwd * 0.55 + Vector3(0, h, 0)) and Detour.ship_at(global_position + fwd * 0.5, 0.05).is_empty():
				velocity.y = sqrt(26.0 * (h + 0.07))  # ровно на эту ступень
	_trod += Vector2(was.x - global_position.x, was.z - global_position.z).length() + ran
	if _trod > 1.4:
		_trod = 0.0
		if is_on_floor():
			G.trails.step(global_position)
	# Топчется в тупике: шагает, а к цели не ближе.
	if sp <= 0.0 or _goal != _aimed or dir.length() < _best - 0.4:
		_aimed = _goal
		_best = dir.length()
		_vain = 0.0
	else:
		_vain += dt
	# Скребётся о стенку: шаги вроде есть, а место то же. Тогда не ждёт, пока совсем упрётся, а ищет другую дорогу.
	if sp <= 0.0 or aside != Vector3.ZERO or _mark == Vector3.INF or G.flat(global_position - _mark).length() > 1.2:
		_mark = global_position
		_mark_t = 0.0
	else:
		_mark_t += dt
	if _mark_t > (2.5 if _path_v < 2 and sp > 0.9 else 4.0) and (brain != null or not _steps.is_empty()):  # вброд и перед тем, как бросить дело, терпит дольше
		_mark_t = 0.0
		_stuck = 0.0
		_baffled()
	elif sp > 0.0 and _vain > 6.0 and d <= 25.0:
		_vain = 0.0
		_hand = -_hand
		_goal = global_position + dir.normalized().rotated(Vector3.UP, _hand * G.rng.randf_range(1.2, 2.2)) * G.rng.randf_range(5.0, 9.0)
	elif sp > 0.0 and aside == Vector3.ZERO and gone < sp * dt * 0.3:
		_stuck += dt
		if _stuck > 1.6 and (brain != null or not _steps.is_empty() or _path_v < 2):
			_stuck = 0.0
			_baffled()
		elif _stuck > 2.5:
			_stuck = 0.0
			# Застрял: выбирает другое место, а если далеко от чужих глаз - просто оказывается у цели.
			if _goal == home and global_position.distance_to(home) < 7.5:
				_enter_home()
			elif d > 25.0 and Rim.leap(global_position, _goal):
				global_position = _goal + Vector3(0, 0.5, 0)
			else:
				_goal = global_position + Vector3(G.rng.randf_range(-4, 4), 0, G.rng.randf_range(-4, 4))
	else:
		_stuck = maxf(0.0, _stuck - dt)
	part = Laps.cut(&"шаг людей: счёт после хода", part)
	_over(dt, gone / dt, d)
	Laps.shut(&"шаг людей: вещи под ногами", part)
	_animate(dt, 0.0 if sp <= 0.0 and state == "sit" else gone / dt, d)


# --- вода


var _rise := 0.0  # насколько то, на чём стоит издали, выше рельефа: бревно, штабель, сетка земли
var _rise_to := 0.0
var _rise_t := 0.0
var _rose_at := Vector3.INF


## Издали идёт по высотам рельефа, а под ногами бывает штабель, бревно и сама сетка земли чуть иная: без этого стоял в них по колено.
func _stand_up(dt: float, d: float, was: float) -> void:
	_rise_t -= dt
	# Хотел идти, а стоит у края воды - тоже стоит: опора могла уйти и из-под него, хоть бы и сходни отчалившего судна.
	var still := state == "idle" or state == "walk" and _rose_at != Vector3.INF and G.flat(global_position - _rose_at).length() < 0.002
	if not still or _afloat:
		_void = false
		_sink = 0.0
	if d > 70.0 or _afloat or _swim > 0.0:
		_rise_to = 0.0
	elif _rise_t <= 0.0 or state == "walk" and d < 45.0:
		# На ходу - каждый его шаг: штабель в два бревна он проходит за треть секунды, и с проверкой раз в пятую долю шёл сквозь него.
		_rise_t = 0.2
		var p := global_position
		if state != "walk" and not _void and _same_ground(p, 2):
			_rise = move_toward(was, _rise_to, dt * 8.0)
			global_position.y += _rise
			_rose_at = global_position
			return
		var h := G.ray(p + Vector3(0, 0.8, 0), p - Vector3(0, 0.6, 0), G.LAYER_BUILD | G.LAYER_TERRAIN)
		_rise_to = (h.position as Vector3).y + Boarding.skin(h) - p.y if not h.is_empty() else 0.0
		if _rise_to < 0.0:
			_rise_to = maxf(_rise_to, minf(0.0, Dockside.pave(p) - p.y))  # на набережной не ниже её мостовой, хоть тело есть только у стенки под ней
		if state == "walk" and _way.is_empty():
			var over := G.ray(p + Vector3(0, 1.9, 0), p + Vector3(0, 0.75, 0), G.LAYER_BUILD)
			var slab: Build.Piece = G.build.piece_at(over.collider, over.shape) if not over.is_empty() else null
			if slab and slab.item in ["block", "ashlar", "log"] and ((over.position as Vector3).y > p.y + maxf(_rise_to, 0.0) + 0.12 or AABB(-slab.size * 0.5, slab.size).has_point(slab.xf.affine_inverse() * (p + Vector3(0, maxf(_rise_to, 0.0) + 0.4, 0)))):
				_shed(p, over, dt)  # считая от того, на чём стоит: с нижнего бревна верхнее - уже стена
			elif not over.is_empty() and not is_nan(lofty(over)) and lofty(over) < p.y + maxf(_rise_to, 0.0) + 0.3:
				_shed(p, over, dt)  # бочка или стол на полу выше рельефа: с рельефа луч их не доставал
		if _rise_to > 0.1 and _rise_to <= STEP:
			# Над нижней жердью бывает ещё одна, выше луча: на такую не встают, загон перелезают целиком.
			var top := G.ray(p + Vector3(0, 1.45, 0), p + Vector3(0, 0.8, 0), G.LAYER_BUILD)
			var rail: Build.Piece = G.build.piece_at(top.collider, top.shape) if not top.is_empty() else null
			if rail and rail.item == "stick":
				h = top
				_rise_to = (h.position as Vector3).y - p.y
		if _rise_to > STEP and not is_nan(lofty(h)):
			_rise_to = 0.0  # через стол и бочку поверху не ходят
			_shed(p, h, dt)
		elif _rise_to > STEP:
			_over_rail(p, h, dt)
		_void = still and h.is_empty() and _baseless(p)
	_rise = move_toward(was, _rise_to, dt * 8.0)
	global_position.y += _rise
	if _void:
		_sink_down(dt)
	_rose_at = global_position


var _thing_t := 0.0
var _void := false  # стоит издали, а под ногами пусто
var _sink := 0.0  # падает, м/с


## Издали на месте стоят без шагов, и высоту никто не правил: чья опора пропала или кто сошёл с края и встал, висел бы, пока не пойдёт.
func _baseless(p: Vector3) -> bool:
	if not state in ["idle", "walk"] or _lying or not _steps.is_empty() and (_steps[0].get("high", false) or _steps[0].has("ride") or _steps[0].has("rising")):
		return false
	if Dockside.pave(p) > p.y - 0.6 or G.world.surface(p.x, p.z, p.y + 0.5) > p.y - 0.3:
		return false
	return G.ray(p + Vector3(0, 0.8, 0), p - Vector3(0, 0.6, 0), G.SOLID, [get_rid()] as Array[RID]).is_empty()


func _sink_down(dt: float) -> void:
	var p := global_position
	_sink = minf(_sink + 13.0 * dt, 14.0)
	var h := G.ray(p + Vector3(0, 0.3, 0), p - Vector3(0, 8.0, 0), G.SOLID, [get_rid()] as Array[RID])
	var low := maxf((h.position as Vector3).y if not h.is_empty() else -INF, G.world.surface(p.x, p.z, p.y + 0.5))
	var l := G.water.level(p)
	if l > -900.0 and l - low > SWIM * scale.y:
		low = l - DRAFT * scale.y
	global_position.y = maxf(p.y - _sink * dt, minf(low, p.y))
	velocity = Vector3(0, -_sink, 0)
	if global_position.y <= low + 0.01:
		_void = false
		_sink = 0.0
		velocity = Vector3.ZERO


## Стоит дома внутри стола или лавки: отходит на свободное место, и своё место в доме теперь там. Боком его зажимало между столом и стулом.
func _beside_thing(p: Vector3) -> void:
	_thing_t = 1.0
	for k in 10:
		for i in 12:
			var a := i * TAU / 12.0 + _yaw
			var o := p + Vector3(cos(a), 0, sin(a)) * (0.4 + k * 0.25)
			if not G.ray(o + Vector3(0, 1.1, 0), o + Vector3(0, 0.12, 0), G.LAYER_BUILD).is_empty() or not fits(o + Vector3(0, 0.03, 0)):
				continue
			if G.ray(o + Vector3(0, 0.3, 0), o - Vector3(0, 0.3, 0), G.LAYER_BUILD).is_empty() or not G.ray(p + Vector3(0, 1.35, 0), o + Vector3(0, 1.35, 0), G.LAYER_BUILD).is_empty():
				continue  # пола нет или за стеной
			if G.flat(home - p).length() < 1.2:
				home = Vector3(o.x, home.y, o.z)
			_goal = o
			_way = PackedVector3Array([o])
			_exit = true
			_pause = 0.0
			return


## Вещь встала туда, где кто-то стоит, - вырос штабель, причалил плот: тот отходит ближним боком, а не остаётся внутри. xf - середина вещи.
static func clear_out(xf: Transform3D, half: Vector3) -> void:
	if not G.folk:
		return
	for v: Variant in G.folk.people:
		if not is_instance_valid(v):
			continue
		var q := v as Person
		if q.dead or q.boarding != null or q._afloat or q._placed or q.state in ["sit", "sleep"] or not q._way.is_empty() or not q.is_inside_tree() or q.global_position.distance_squared_to(xf.origin) > 100.0:
			continue
		var p := q.global_position
		var o := xf.affine_inverse() * (p + Vector3(0, 0.2, 0))
		if absf(o.x) > half.x + 0.1 or absf(o.z) > half.z + 0.1 or absf(o.y) > half.y:
			continue
		var gap := Vector2(half.x - absf(o.x), half.z - absf(o.z))
		var out := xf.basis.x * (1.0 if o.x >= 0.0 else -1.0) if gap.x < gap.y else xf.basis.z * (1.0 if o.z >= 0.0 else -1.0)
		q._way = PackedVector3Array([p + (out * Vector3(1, 0, 1)).normalized() * (minf(gap.x, gap.y) + 0.45)])
		q._gate = {}
		q._exit = true
		q._pause = 0.0


var _scale_t := 0.0  # издали лезет вверх: ещё столько не отворачивает от того, на что лезет
var _shed_by := {}  # что последним вытолкнуло его вбок


## Издали тоже упираются: стена выталкивает навстречу шагу, луч водит туда-сюда у ямы или забора. Вблизи такого давно ведут другой дорогой, а
## дальний топтался на месте до утра. Стоит в том же шаге пять секунд, хотя идёт, - ищет другую дорогу, а в третий раз отходит в сторону.
func _mired(want: bool, dir: Vector3, sp: float, dt: float) -> void:
	if not want or _queued or _mark == Vector3.INF or G.flat(global_position - _mark).length() > 1.2:
		_mark = global_position
		_mark_t = 0.0
		_shed_by = {}
		return
	_mark_t += dt
	if _mark_t < 5.0:
		return
	_mark = Vector3.INF
	_mark_t = 0.0
	if G.game.auto:
		var c := global_position + Vector3(0, 0.6, 0)
		var on := (dir * Vector3(1, 0, 1)).normalized()
		var h := G.ray(c, c + on * 1.4, G.SOLID | G.LAYER_TREE, [get_rid()])
		print("    топчется вдали: %s, %s, стоит %s, цель %s, ход %.2f, отвернул %.1f, дорога %s, упирался %d, впереди %s, вытолкнуло %s, яма %s, уступ %s, вода %.2f, до игрока %.0f" % [pname, state, global_position.snappedf(0.1), _goal.snappedf(0.1), sp, _veer, Array(_path).map(func(p: Vector3) -> Vector3: return p.snappedf(0.1)), _path_v, _what(h), _what(_shed_by), _hole(on * 0.9), _ridge(on, 1.3), _wet, global_position.distance_to(G.player.global_position)])
	if brain != null or not _steps.is_empty() or _path_v < 2:
		_baffled()
	else:
		_path_v = 0
		_snags.clear()
		_goal = global_position + Vector3(G.rng.randf_range(-4, 4), 0, G.rng.randf_range(-4, 4))  # отойдёт и пойдёт домой с другого места


static func _what(h: Dictionary) -> String:
	if h.is_empty() or not is_instance_valid(h.collider):
		return "-"
	var q: Build.Piece = G.build.piece_at(h.collider, h.shape) if h.has("shape") else null
	return "%s у %s" % [q.item, q.xf.origin.snappedf(0.1)] if q else str(h.collider)


## Издали оказался внутри цоколя, штабеля или бочки: выходит из него ближним боком, а не стоит в нём по пояс.
func _shed(p: Vector3, h: Dictionary, dt: float) -> void:
	_shed_by = h
	var out := p - (h.collider as Node3D).global_position
	var q: Build.Piece = G.build.piece_at(h.collider, h.shape) if h.has("shape") else null
	if q:
		var o := q.xf.affine_inverse() * p
		var gap := q.size * 0.5 - o.abs()
		out = q.xf.basis.x * signf(o.x) if gap.x < gap.z else q.xf.basis.z * signf(o.z)
	elif h.collider is Wares:
		out = (h.collider as Wares).aside(p)
	out = (out * Vector3(1, 0, 1)).normalized()
	if out != Vector3.ZERO:
		global_position += out * (3.0 if h.collider is Wares else 1.5) * dt  # быстрее, чем шёл сквозь него
		_rise_t = 0.0


## Уступ набережной выше шага, а идти именно на неё: забирается руками и ногами, а не толчётся у стенки. true - полез.
func _scale_up() -> bool:
	if boarding != null or not is_on_wall() or not is_on_floor():
		return false
	var p := global_position
	var ramp: bool = not _steps.is_empty() and _steps[0].has("ramp")
	var f := (((_steps[0].go as Vector3) - p) * Vector3(1, 0, 1)).normalized() if ramp else Vector3(-sin(_yaw), 0, -cos(_yaw))
	if not ramp and not Dockside.pave(p + f * 0.8) > p.y + STEP:
		return false  # без дела лезут только на набережную: домой по ней идут и те, кому шага к всходу никто не назначал
	for r: float in [0.55, 0.8]:
		var a := p + f * r
		var h := G.ray(a + Vector3(0, 1.35, 0), a + Vector3(0, 0.4, 0), G.LAYER_BUILD)
		if h.is_empty() or (h.normal as Vector3).y < 0.8 or not is_nan(lofty(h)):
			continue
		var top := (h.position as Vector3).y
		if not Person.fits(Vector3(a.x, top + 0.02, a.z)):
			continue
		Boarding.walk(self, [Vector3(p.x, top + 0.03, p.z), Vector3(a.x, top + 0.03, a.z)])
		if boarding != null:
			boarding.rising = true
			return true
	return false


## Под ногами жердь загона. Идёт внутрь или наружу - перелезает поверху, а не стоит на нижней жерди, пройдя сквозь верхнюю; остановился тут -
## отходит в сторону.
func _over_rail(p: Vector3, h: Dictionary, dt: float) -> void:
	var q: Build.Piece = G.build.piece_at(h.collider, h.shape)
	if q == null or q.item != "stick":
		return
	if state != "walk":
		var z := (q.xf.basis.z * Vector3(1, 0, 1)).normalized()
		global_position += z * (1.0 if z.dot(p - q.xf.origin) >= 0.0 else -1.0) * 0.8 * dt
		_rise_t = 0.0
		return
	var top := G.ray(p + Vector3(0, 1.6, 0), p + Vector3(0, 0.75, 0), G.LAYER_BUILD)
	if not top.is_empty():
		_rise_to = (top.position as Vector3).y - p.y


const SWIM := 1.05  # вода глубже этого, в росте жителя, - поплыл; мельче - бредёт
const DRAFT := 1.10  # насколько погружён пловец, считая от подошв стоящего
const HIPS := 0.68  # высота таза над подошвами в мерках тела

var _wet := 0.0  # сколько воды над подошвами
var _level := -999.0  # где здесь вода, как спрашивал последний раз
var _afloat := false
var _swim := 0.0  # 0 - на ногах, 1 - лёг на воду
var _lean := 0.6
var _oar := 0.0  # доля гребка
var _dry := true  # палуба под ногами или сухой подпол: вода вокруг не в счёт
var _dry_t := 0.0


var _edge_t := 0.0  # сколько стоит у края, не находя прохода


const LEDGE := 0.8  # с настила выше этого не шагают и на мель: идут к сходу


## Идёт по пирсу или мосткам, а впереди вода: берёт вдоль края. Прохода нет долго - пусть прыгает, иначе простоит до вечера.
func _brink(dir: Vector3, dt: float) -> Vector3:
	var p := global_position
	var l := _level  # спросил только что, см. _wade
	var bed := G.world.top(p.x, p.z)
	if _afloat or l < -900.0 or p.y < l + 0.15 or bed > l - 0.7 and p.y - bed < LEDGE:
		_edge_t = 0.0
		return dir  # не над водой
	var d := (dir * Vector3(1, 0, 1)).normalized()
	for a: float in [0.0, 0.6, -0.6, 1.2, -1.2, 1.9, -1.9]:
		var w := d.rotated(Vector3.UP, a)
		if _footed(p + w * 0.55, p.y, l):
			_edge_t = maxf(0.0, _edge_t - dt)
			return dir if a == 0.0 else w * maxf(dir.length(), 1.0)
	_edge_t += dt
	return dir if _edge_t > 6.0 or not _footed(p, p.y, l) else Vector3.ZERO  # у края ждёт тот, кто на нём стоит, а не кто уже за ним


## Есть ли на что ступить в этой точке, не падая в воду.
func _footed(p: Vector3, y: float, l: float) -> bool:
	var bed := G.world.top(p.x, p.z)
	if bed > l - 0.7 and y - bed < LEDGE or absf(Dockside.pave(p) - y) < 0.8:
		return true
	return not G.ray(Vector3(p.x, y + 0.7, p.z), Vector3(p.x, y - 0.9, p.z), G.LAYER_BUILD | G.LAYER_VEHICLE).is_empty()


var _pier_t := 0.0


## Доплыл до пирса или набережной: вылезает по сваям ногами и руками. true - полез.
func _pier_up(dt: float) -> bool:
	_pier_t -= dt
	if _pier_t > 0.0 or boarding != null:
		return false
	_pier_t = 0.4
	var f := Vector3(-sin(_yaw), 0, -cos(_yaw))
	var l := G.water.level(global_position)
	var a := global_position + f * 0.8
	var h := G.ray(Vector3(a.x, l + 3.4, a.z), Vector3(a.x, l + 0.25, a.z), G.LAYER_BUILD)
	if h.is_empty() or (h.normal as Vector3).y < 0.7:
		return false
	var top := (h.position as Vector3).y
	var p := global_position
	if not G.ray(Vector3(p.x, l + 0.4, p.z), Vector3(p.x, top + 1.7, p.z), G.LAYER_BUILD).is_empty() or not G.ray(Vector3(a.x, top + 0.2, a.z), Vector3(a.x, top + 1.7, a.z), G.LAYER_BUILD).is_empty():
		return false  # над головой настил: плывёт дальше, до края
	Boarding.walk(self, [Vector3(p.x, top + 0.1, p.z), Vector3(a.x, top + 0.05, a.z)])
	if boarding != null:
		boarding.rising = true
	return boarding != null


## Вода по пояс замедляет, глубже - плывёт. Возвращает, как быстро идёт на самом деле.
func _wade(sp: float, dt: float) -> float:
	var l := G.water.level(global_position)
	_level = l
	_wet = l - global_position.y if l > -900.0 else 0.0
	_dry_t -= dt
	if _wet < 0.45:
		_dry_t = 0.0
	elif _dry_t <= 0.0:
		_dry_t = 0.4
		_dry = _on_dry()
	if _wet >= 0.45 and _dry:
		_wet = 0.0
	_afloat = _wet > (0.97 if _afloat else SWIM) * scale.y
	var was := _swim
	_swim = move_toward(_swim, 1.0 if _afloat else 0.0, dt * 2.4)
	if was > 0.0 and _swim <= 0.0 and not _lying:
		_sk.rotation = Vector3.ZERO
		_sk.position = Vector3(0, _hop, 0)
		if _load.visible and not _steps.is_empty():
			_carry(_steps[0].get("carry", ""))
	return minf(sp * 0.72, 1.75) if _afloat else sp * lerpf(1.0, 0.6, smoothstep(0.35, 0.95, _wet / scale.y))


func _on_dry() -> bool:
	if not G.water.covers(global_position + Vector3(0, 0.4, 0)):
		return true
	for n in G.game.vehicles.get_children():
		var v := n as Vehicle
		if v and v.global_position.distance_to(global_position) < v._len + 3.0 and v.keeps_dry(global_position):
			return true
	return false


## Кроль с поднятой головой: тело ложится на воду, руки гребут по очереди, ноги мелко бьют. Стоит на месте - держится стоя.
## С ношей толкает её перед собой и работает одними ногами.
func _crawl(dt: float, sp: float, dist: float) -> void:
	var w := smoothstep(0.0, 1.0, _swim)
	var go := smoothstep(0.15, 0.7, sp)
	_lean = lerpf(_lean, lerpf(0.42, 1.16, go), 1.0 - exp(-dt * 3.5))
	var l := _lean * w
	var top := _wet / scale.y
	var lie := smoothstep(0.42, 1.16, _lean)
	var tm := Time.get_ticks_msec() * 0.001 + float(seed_v % 50)
	_sk.rotation = Vector3(-l, 0, 0)
	_sk.position = Vector3(0, lerpf(0.0, top - lerpf(0.52, 0.17, lie) + sin(tm * 1.7) * 0.02 - HIPS * cos(l), w) + _hop, HIPS * sin(l))
	if _swim < 0.35:
		return
	var was := _oar
	_oar = fmod(_oar + dt * lerpf(2.4, 4.6, go), TAU)
	var k := 1.0 - exp(-dt * 20.0)
	var push := _load.visible
	var roll := sin(_oar) * 0.24 * lie * (0.0 if push else 1.0)
	_sk.shift("hips", Vector3.ZERO, k)
	_pose("hips", Vector3(0, roll, 0), k)
	_pose("chest", Vector3(0.14 * lie, 0, 0), k)
	_pose("head", Vector3(l * 0.86, -roll, 0), k)
	for q: String in ["L", "R"]:
		var o := 1.0 if q == "R" else -1.0
		var ph := _oar + (PI if q == "R" else 0.0)
		_pose("leg" + q, Vector3(-0.16 * lie + sin(_oar * 3.0 + (PI if q == "R" else 0.0)) * lerpf(0.34, 0.22, lie), 0, 0.03 * o), k)
		if push:
			_pose("arm" + q, Vector3(2.75, 0, 0.10 * o), k)
		elif lie > 0.35:
			_pose("arm" + q, Vector3(3.0 - ph - 0.35 * sin(ph), 0, 0.14 * o), k)
		else:
			_pose("arm" + q, Vector3(0.75 + 0.30 * sin(_oar), 0, (0.75 + 0.35 * cos(_oar)) * o), k)
	if push:
		# Ноша плывёт впереди, пловец держится за её край.
		var long := (_load.get_aabb().size * _load.scale).x
		_load.transform.origin = Vector3(0, top - 0.04, -0.95 - minf(long, 3.0) * 0.5 if long > 1.2 else -1.15)
	if dist < 16.0 and lie > 0.5 and not push and fmod(was + 0.6, PI) > fmod(_oar + 0.6, PI):
		var h := global_transform * Vector3(0.22 if _oar > PI else -0.22, top + 0.02, -1.25)
		Fx.burst(h, Color("e4f3f4"), 4, 1.1, 0.03)
		G.snd.any("splash", 3, h, -20.0)


const EYES := 0.52  # ближе этого голова уже в глазах у игрока


## Чем бы ни был занят, в самое лицо игроку не лезет: сдвигается на полшага, если есть куда.
func _off_eyes(dt: float) -> void:
	var p := G.player
	_past = maxf(0.0, _past - dt)
	if not _way.is_empty() and _past > 0.0:
		return  # уже ждал, пока игрок отойдёт от входа, и теперь протискивается мимо: оттолкни его, и он не выйдет никогда
	var v := (global_position - p.global_position) * Vector3(1, 0, 1)
	if v.length() >= EYES or absf(global_position.y - p.global_position.y) > 1.2 or p.vehicle != null or p.deck != null or p.rest != "" or collision_layer == 0:
		return
	var out := v.normalized() if v.length() > 0.04 else global_basis.x
	if _past > 0.0 and _path_to != Vector3.INF and G.flat(_path_to - global_position).length() > 0.3:
		out = ((_path_to - global_position) * Vector3(1, 0, 1)).normalized()  # протиснулся - и дальше, куда шёл, а не назад в проём
	for a: float in [0.0, 0.9, -0.9, 1.6, -1.6]:
		var w := out.rotated(Vector3.UP, a)
		var c := global_position + Vector3(0, 0.7, 0)
		if G.ray(c, c + w * 0.4, G.SOLID, [get_rid()]).is_empty():
			global_position += w * minf(EYES - v.length() + 0.02, 1.6 * dt)
			return


const SHOULDER := 0.62  # ближе друг к другу не стоят
const ROUND := 1.5  # с такого расстояния обходят того, кто стоит на дороге

var _crowd_t := 0.0
var _crowd := Vector3.ZERO
var _tails := false  # впритык за тем, кто идёт туда же


## Идёт ли сам. Кто занят или стоит, а его лишь потеснили, тот не идёт: его обходят, а не толкают дальше.
func _goes() -> bool:
	var v := velocity.x * velocity.x + velocity.z * velocity.z
	return v > 0.81 or not state in ["sit", "sleep", "idle", "work"] and (v > 0.09 or _gait > 0.3)


## Это место у прилавка: навес открыт, и столбы обходят, даже когда уже стоят под ним.
static func _at_stall(v: Dictionary, p: Vector3) -> bool:
	var i := Trial._plot(v, p) if not v.is_empty() else -1
	return i >= 0 and (v.done[i] as String).begins_with("stall")


## Сел туда, где уже сидят: встаёт и отсаживается. За столом, на своей постели и в лодке места заданы, там не двигаются.
func _on_lap(e: Vector3) -> bool:
	return state == "sit" and e.length() > 0.75 and not _bench and lodging == null and collision_mask != 0


## Идёт, а кто-то в той же точке: берёт в сторону. Тот впереди и мешает - пропускает его, сам чуть отстаёт и держится правее: иначе двое
## к одной цели так и шли бы друг в друге. Стоящего и сидящего просто обходит, не сбавляя шага. Отдаёт [куда, как быстро].
func _jostle(dir: Vector3, sp: float, e: Vector3) -> Array:
	var u := (dir * Vector3(1, 0, 1)).normalized()
	if u == Vector3.ZERO:
		return [dir, sp]
	if _tails and e.dot(u) < -0.3 * e.length():
		sp *= 0.55
		e += u.cross(Vector3.UP) * 0.6 * e.length()
	var to := u + e * 0.8
	return [to.normalized() * dir.length() if to.length() > 0.05 else dir, sp]


const YARD := ROUND + 0.5  # клетка: за кадр никто не уйдёт дальше запаса

static var _yards: Dictionary = {}  # клетка -> кто в ней и в соседних
static var _yards_at := -1


## Кто может оказаться ближе ROUND. Всех раскладывает по клеткам первый, кто спросил в этом кадре: раньше каждый перебирал каждого, и в
## городке это тысячи проверок за секунду ради двух-трёх соседей.
static func _beside(p: Vector3) -> Array:
	if _yards_at != Engine.get_process_frames():
		_yards_at = Engine.get_process_frames()
		_yards.clear()
		for q: Variant in G.folk.people:
			if not is_instance_valid(q) or not (q as Person).is_inside_tree():
				continue
			var at := (q as Person).global_position
			var c := Vector2i(floori(at.x / YARD), floori(at.z / YARD))
			if _yards.has(c):
				(_yards[c] as Array).append(q)
			else:
				_yards[c] = [q]
	var me := Vector2i(floori(p.x / YARD), floori(p.z / YARD))
	var out: Array = []
	for x in range(-1, 2):
		for z in range(-1, 2):
			var l: Variant = _yards.get(me + Vector2i(x, z))
			if l != null:
				out.append_array(l)
	return out


## Двое не занимают одно место: чуть расходятся, не поворачиваясь. Отдаёт, куда посторониться, 0..1.
func _elbow(dt: float, every := 0.18, go := false) -> Vector3:
	_crowd_t -= dt
	if _crowd_t > 0.0:
		return _crowd
	_crowd_t = every + float(seed_v % 5) * 0.01
	_crowd = Vector3.ZERO
	_tails = false
	if collision_layer == 0 or _afloat or _lying:
		return _crowd
	var fwd := Vector3(-sin(_yaw), 0, -cos(_yaw))
	var me := global_position
	for q: Variant in _beside(me):
		if not is_instance_valid(q) or q == self or q._lying or q.collision_layer == 0 or not q.is_inside_tree():
			continue
		var d: Vector3 = me - q.global_position
		if absf(d.x) >= ROUND or absf(d.z) >= ROUND or absf(d.y) > 1.2:
			continue  # почти все: каждого проверяет каждый, и расспрашивать дальних незачем
		d.y = 0.0
		var still: bool = go and not q._goes()
		if still and G.flat(_path_to - q.global_position).length() > (0.9 if brain else 0.45):  # со своим разумом идут к человеку, а житель - к месту
			# Впереди стоят, сидят или работают: обходит заранее. Кто идёт к этому самому человеку, тот не сворачивает.
			var far := -d.dot(fwd)
			var by := d + fwd * far
			if far > 0.0 and far < ROUND and by.length() < SHOULDER:
				_crowd += (by.normalized() if by.length() > 0.05 else fwd.cross(Vector3.UP)) * (1.0 - far / ROUND) * 1.1
				continue
		if absf(d.x) > SHOULDER or absf(d.z) > SHOULDER:
			continue
		var l := d.length()
		var need := SHOULDER * (0.8 if kid or q.kid else 1.0)
		if l >= need:
			continue
		if l < 0.04:
			var a := float(seed_v % 628) / 100.0 + (0.0 if get_instance_id() < q.get_instance_id() else PI)
			d = Vector3(cos(a), 0, sin(a))
		_crowd += d.normalized() * clampf((need - l) / need * 1.6, 0.25, 1.0)
		_tails = _tails or go and not still and d.dot(fwd) < 0.0 and Vector3(-sin(q._yaw), 0, -cos(q._yaw)).dot(fwd) > 0.3
	_crowd = _crowd.limit_length(1.0)
	# Не в огонь и не в стену.
	if _crowd != Vector3.ZERO:
		var c := global_position + Vector3(0, 0.6, 0)
		if not G.ray(c, c + _crowd.normalized() * 0.5, collision_mask, [get_rid()]).is_empty() or G.fires.list.any(func(f: Fire) -> bool: return f.lit and f.global_position.distance_to(global_position + _crowd * 0.4) < 0.75):
			_crowd = _crowd.cross(Vector3.UP)
	return _crowd


var _duck := 0.0  # насколько пригнулся под низкой крышей
var _duck_t := 0.0
var _under := false


## В шалаше не стоят во весь рост: входят и выходят согнувшись, а замешкался - сидят.
func _stoop(dt: float) -> void:
	_duck_t -= dt
	if _duck_t <= 0.0:
		_duck_t = 0.25
		_under = Detour.hut_over(global_position, 0.12)
	_duck = move_toward(_duck, 1.0 if _under and not _lying else 0.0, dt * 3.5)


## Своим и просителям не положено лезть в лицо: идут мимо игрока, а не сквозь него, встают в двух шагах и расступаются,
## когда он идёт на них. Отдаёт [куда идти, как быстро, шаг в сторону лицом к игроку].
const ELBOW := 1.7

## Можно ли туда свернуть: впереди не стена и не край, за которым вода.
func _passable(w: Vector3) -> bool:
	var p := global_position
	var c := p + Vector3(0, 0.6, 0)
	if not G.ray(c, c + w * 1.6, collision_mask, [get_rid()]).is_empty():
		return false
	for k: float in [0.7, 1.5]:
		var at := p + w * k
		var l := G.water.level(at)
		if l > -900.0 and p.y > l - 0.3 and not _footed(at, p.y, l):
			return false
	return true


const ROUND_FROM := 7.0  # м: отсюда уже берут стороной, а не сворачивают под ногами

var _aside := false
var _round := 0.0  # с какой стороны обходит игрока: выбрал и держится


func _give_way(dir: Vector3, sp: float) -> Array:
	var p := G.player
	if _angry > 0.0 or _scare > 0.0 or _talk > 0.0 or _on or p.vehicle != null or p.deck != null or p.rest != "" or brain != null and not brain.polite or state in ["sit", "sleep"] and sp <= 0.0:
		_aside = false
		return [dir, sp, Vector3.ZERO]
	var me := (global_position - p.global_position) * Vector3(1, 0, 1)
	var r := me.length()
	var out := me / r if r > 0.05 else global_basis.z
	# Занятый делом подойдёт к штабелю и стройке, даже если игрок стоит у самого места: обойдёт его, но не будет ждать.
	var busy := not _steps.is_empty()
	var room := 0.80 if busy else 0.95 if not _gate.is_empty() and Doorway.inside(_gate, global_position) else ELBOW
	var u := dir.normalized()
	if sp > 0.0 and u != Vector3.ZERO:
		_aside = false
		if _press > 0.0:
			if r > (0.8 if busy or not _gate.is_empty() else 1.0) or u.dot(out) > 0.0:  # без дела и на улице ближе шага не протискиваются
				return [dir, sp * 0.8, Vector3.ZERO]
			if (me + dir).length() < 0.8:
				return [Vector3.ZERO, 0.0, Vector3.ZERO]  # игрок стоит на самом месте: ближе уже некуда
			var by := Vector3.UP.cross(out)
			return [by * (1.0 if u.dot(by) >= 0.0 else -1.0) + out * 0.5, sp * 0.8, Vector3.ZERO]
		var side := signf(u.dot(Vector3.UP.cross(out)))
		var past := Vector3.UP.cross(out) * (side if side != 0.0 else 1.0)
		if r < room:
			return [(past + out * 0.8) if u.dot(out) < 0.4 and _passable((past + out * 0.8).normalized()) else dir, sp, Vector3.ZERO]
		var on := -me.dot(u)  # сколько до самого близкого места на пути
		if on <= 0.0:
			_round = 0.0
			return [dir, sp, Vector3.ZERO]
		# Угол, который огибают по дороге, - не цель: у него не ждут, а обходят и игрока.
		if not busy and _path.size() <= 1 and on > dir.length() - 0.2 and (me + dir).length() < room:
			if r > room + 0.45:
				return [dir, sp, Vector3.ZERO]  # идёт к самому игроку: подходит, чтобы можно было говорить, а не встаёт поодаль
			_yaw = lerp_angle(_yaw, atan2(me.x, me.z), lag(0.1))
			return [Vector3.ZERO, 0.0, Vector3.ZERO]  # цель у самых ног игрока: ждёт в двух шагах
		# Обходит по касательной к кругу около игрока: издали это несколько градусов, и поворот растёт сам, пока подходит. Раньше шёл
		# прямо, а в трёх шагах сворачивал вбок под прямым углом.
		var wide := room + 0.25
		var reach := dir.length() if absf(dir.length() - 1.0) > 0.02 else 1e9  # единичная длина - только направление
		if reach < 1e8 and (me + dir).length() < wide:
			wide = maxf(0.7, (me + dir).length() - 0.05)  # цель у самого игрока: круг меньше, чтобы до неё дойти
		if (me + u * minf(on, reach)).length() >= wide:
			_round = 0.0
			return [dir, sp, Vector3.ZERO]
		var k := asin(clampf(wide / r, 0.0, 1.0))
		var across := Vector3.UP.cross(out)
		if _round == 0.0:
			_round = side if side != 0.0 else 1.0
		var one := -out * cos(k) + across * sin(k) * _round
		if not _passable(one):
			# С той стороны стена или край причала: берёт другой, а нет и её - идёт как шёл, но не в воду.
			one = -out * cos(k) - across * sin(k) * _round
			if not _passable(one):
				return [dir, sp, Vector3.ZERO]
			_round = -_round
		# Начинает забирать понемногу: на самой границе иначе вилял бы, то замечая игрока, то нет.
		return [u.rotated(Vector3.UP, u.signed_angle_to(one, Vector3.UP) * smoothstep(ROUND_FROM, 4.5, r)) * dir.length(), sp, Vector3.ZERO]
	# Стоит: игрок подошёл вплотную - отступает, не поворачиваясь спиной; идёт на него - уходит вбок.
	if r > room + (0.10 if _aside else -0.25):
		_aside = false
		return [dir, sp, Vector3.ZERO]
	var run := G.flat(p.velocity)
	var near := smoothstep(0.9, 1.5, r)
	var step := out
	if run.length() > 0.6:
		var way := Vector3(run.x, 0, run.y).normalized()
		var across := Vector3.UP.cross(way)
		# Чем ближе подошли, тем прямее пятится: кто поворачивает следом, всё равно не упрётся в лицо.
		step = (out * lerpf(2.2, 0.5, near) + across * (1.0 if out.dot(across) >= 0.0 else -1.0)).normalized()
	for a: float in [0.0, 0.9, -0.9, 1.6, -1.6]:
		var q := step.rotated(Vector3.UP, a)
		var c := global_position + Vector3(0, 0.6, 0)
		var at := global_position + q * 0.8
		# Щупают по ширине плеч: луч из середины проходил мимо угла стены, а тело упиралось в него, и он стоял вплотную.
		var arm := Vector3.UP.cross(q) * 0.26
		if q.dot(out) > -0.3 and G.world.water_level(at.x, at.z) < G.world.surface(at.x, at.z, global_position.y + 1.0) + 0.7 and [Vector3.ZERO, arm, -arm].all(func(o: Vector3) -> bool: return G.ray(c + o, c + o + q * 0.7, collision_mask, [get_rid()]).is_empty()):
			_aside = true
			_yaw = lerp_angle(_yaw, atan2(me.x, me.z), lag(0.12))
			return [q, clampf(run.length() * lerpf(1.25, 0.95, near), 1.2, 3.2), q]
	return [dir, sp, Vector3.ZERO]


var _past := 0.0  # протискивается мимо игрока, который стоит в проёме
var _balk_at := Vector3.INF
var _balk_t := 0.0
var _press := 0.0  # ждать больше не станет: проходит вплотную


## Хочет идти, а стоит: ждёт, пока игрок уйдёт с дороги, или своей очереди у входа. Ждут недолго: пленного у костра с места не
## сдвинешь, и к своей постели рядом с ним прошли бы только через сутки. want - ему есть куда идти.
func _balk(want: bool, dt: float) -> void:
	_press = maxf(0.0, _press - dt)
	if not want or _balk_at == Vector3.INF or G.flat(global_position - _balk_at).length() > 0.5:
		_balk_at = global_position
		_balk_t = 0.0
		return
	_balk_t += dt
	if _balk_t > (20.0 if _queued else 4.0):
		_balk_t = 0.0
		_press = 8.0
		var p := G.player.global_position
		if not _queued and G.flat(p - global_position).length() < 2.2:
			# Мешает игрок: его обходят, как любую преграду, если есть где. Негде - протискиваются.
			_block = [Route.slab(Transform3D(Basis.IDENTITY, Vector3(p.x, global_position.y, p.z)), 0.4, 0.4), Route._now() + 9.0]
			_path.clear()
			_path_t = 0.0


const SOLE := 0.022  # башмак снизу круглый и касался земли одной точкой, а носок и пятка висели: на столько он вдавлен
const STEP := 0.47  # ниже этого вещь на земле перешагивают, выше - обходят

var _low: Array = []  # низкое вокруг: [обратное место, полразмера, верх]
var _high: Array = []  # высокое: [след, докуда помнит]
var _low_t := 0.0
var _hop := 0.0  # на сколько поднят над землёй, пока переступает


## Бревно, жердь или доска на земле - не пустота: житель ступает на неё и сходит, а не проходит насквозь.
var _skin := 0.0  # насколько пухлый настил под ногами выше самой детали


func _over(dt: float, sp: float, d: float) -> void:
	_low_t -= dt
	if d > 30.0:
		_raise(0.0)
		return
	if _low_t <= 0.0:
		_low_t = 0.22 + float(seed_v % 7) * 0.01
		_low = _lying_near() if sp >= 0.2 or _hop > _skin + 0.001 else []
		var floor_ := G.ray(global_position + Vector3(0, 0.4, 0), global_position - Vector3(0, 0.3, 0), G.LAYER_BUILD)
		_skin = Boarding.skin(floor_) if not floor_.is_empty() else 0.0
	if sp < 0.2 and _hop <= _skin + 0.001:
		_raise(_skin)
		return
	var up := 0.0
	for q: Array in _low:
		var p: Vector3 = (q[0] as Transform3D) * global_position
		var h: Vector3 = q[1]
		var out := Vector2(maxf(absf(p.x) - h.x, 0.0), maxf(absf(p.z) - h.z, 0.0)).length()
		# Поднимается заранее: нога выносится вперёд на полшага и не должна пройти сквозь вещь. Стоящий рядом стоит на земле.
		var from := 0.30
		var till := 0.72
		if sp < 0.2:
			up = maxf(up, float(q[2]) - global_position.y if out < 0.08 else 0.0)  # либо стоит на вещи, либо рядом на земле: на полпути он висел
		elif out < till:
			up = maxf(up, (float(q[2]) - global_position.y) * (1.0 - smoothstep(from, till, out)))
	_raise(move_toward(_hop, maxf(clampf(up, 0.0, STEP), _skin), dt * maxf(1.4, sp * 1.3)))


## Идёт по палубе местом, что ему задано: через комингс, канат и банку перешагивает, а не проходит насквозь.
func step_over(dt: float, ship: Vehicle = null) -> void:
	var p := global_position
	if p.distance_squared_to(G.player.global_position) > 2025.0:
		_raise(0.0)
		return
	var h := G.ray(p + Vector3(0, 0.75, 0), p + Vector3(0, 0.02, 0), G.LAYER_VEHICLE)
	var up := (h.position as Vector3).y - p.y if not h.is_empty() else 0.0
	up = up if up > 0.05 and up < 0.6 else 0.0
	# На банку в лодке встают и сходят с неё: высота зависит от того, где он сейчас, поэтому подъём и спуск ровные при любом шаге.
	var bench := Berth.bench(ship, p) if ship else 0.0
	if bench > 0.0:
		_raise(move_toward(_hop, bench, dt * 6.0))
		return
	_raise(move_toward(_hop, up, dt * 4.0))


## Дошёл по палубе: снова на досках обеими ногами.
func step_down(dt: float) -> void:
	if _hop > 0.0:
		_raise(move_toward(_hop, 0.0, dt * 4.0))


func _raise(h: float) -> void:
	if h == _hop:
		return
	_sk.position.y += h - _hop
	_load.position.y += h - _hop
	_hop = h


## Вещи под ногами, через которые переступают.
func _lying_near() -> Array:
	var ball := SphereShape3D.new()
	ball.radius = 2.4
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = ball
	q.transform.origin = global_position + Vector3(0, 0.3, 0)
	q.collision_mask = G.LAYER_LOOSE
	var out := []
	var now := Route._now()
	var piled: Array = []
	for hit: Dictionary in get_world_3d().direct_space_state.intersect_shape(q, 16):
		var b := hit.collider as LooseItem
		if b == null or b.linear_velocity.length() > 0.6 or b._size.y < 0.05 and b._size.x < 0.5:
			continue
		var xf := b.global_transform
		# Как лежит: по осям земли, сколько занимает и докуда вверх.
		var s := b._size * 0.5
		var tall := absf(xf.basis.x.y) * s.x + absf(xf.basis.y.y) * s.y + absf(xf.basis.z.y) * s.z
		var ax := xf.basis.x if absf(xf.basis.x.y) < 0.7 else xf.basis.z
		var x := (ax * Vector3(1, 0, 1)).normalized()
		var z := x.cross(Vector3.UP)
		var half := func(d: Vector3) -> float: return absf(xf.basis.x.dot(d)) * s.x + absf(xf.basis.y.dot(d)) * s.y + absf(xf.basis.z.dot(d)) * s.z
		var top := xf.origin.y + (minf(tall, s.y + 0.12) if s.x > 0.6 else tall)
		var lies := Detour.flush(xf, s) if s.x > 0.6 else INF
		if lies < INF:
			# Лежит по земле, хоть бы и вдоль склона: верх считают там, где через него идут, а не посередине.
			top = xf.origin.y + xf.basis.x.y * clampf((global_position - xf.origin).dot(xf.basis.x), -s.x, s.x) + lies
		if lies == INF and top - global_position.y > STEP and top - tall * 2.0 - global_position.y < 1.4:
			piled.append(Route.slab(Transform3D(Basis(x, Vector3.UP, x.cross(Vector3.UP)), xf.origin), half.call(x), half.call(z)))
			continue
		if top - global_position.y < 0.04 or top - global_position.y > STEP or G.flat(xf.origin - global_position).length() > 1.4 + maxf(s.x, s.z):
			continue
		out.append([Transform3D(Basis(x, Vector3.UP, z), xf.origin).affine_inverse(), Vector3(half.call(x), tall, half.call(z)), top])
	for r: Array in Route.lump(piled):
		var known := false
		for h: Array in _high:
			if G.flat((h[0][3] as Transform3D).origin - (r[3] as Transform3D).origin).length() < 0.35:
				known = true
				h[1] = now + 5.0
		if not known:
			_high.append([r, now + 5.0])
			_path_t = 0.0  # увидел кучу на дороге - прикинуть путь заново
	return out


# --- обход домов


var _path := PackedVector3Array()  # углы, мимо которых идёт, последняя точка - цель
var _path_to := Vector3.INF
var _path_t := 0.0
var _path_long := 0.0
var _ask := Vector3.INF  # о какой точке в последний раз думал разум, см. Brain.to
var _exit := false  # выбирается из остова или шалаша, даже если у него свой разум
var _path_free := true  # последняя точка пути - сама цель, а не место, откуда её видно
var _path_v := 0  # сколько раз застрял на этом пути
var _block: Array = []  # [след, до каких пор]: место, где не пробился


## Куда идёт человек со своим разумом: направление часто дают без длины, а обходить надо, зная место.
func _whither(dir: Vector3) -> Vector3:
	if absf(dir.length() - 1.0) > 0.02:
		return dir
	for p: Vector3 in [_ask, brain.bound]:
		if p != Vector3.INF:
			var v := (p - global_position) * Vector3(1, 0, 1)
			if v.length() > 0.8 and v.normalized().dot(dir) > 0.995:
				return v
	return dir


## Куда идти сейчас: к цели или к углу дома, стройки, штабеля, который надо обогнуть.
func _bypass(dir: Vector3, dt: float) -> Vector3:
	var since := Laps.open()
	var at := Time.get_ticks_usec()
	var out := _find_way(dir, dt)
	_road_us += Time.get_ticks_usec() - at
	Laps.shut(&"шаг людей: куда ступить: дорога", since)
	return out


var _root := Vector3.INF  # корень пирса, с которого уходит
var _root_t := 0.0


func _find_way(dir: Vector3, dt: float) -> Vector3:
	if _angry > 0.0 or _scare > 0.0 or dir.length() < 0.8 or village.is_empty():
		_path.clear()
		return dir
	var to := global_position + dir
	if brain == null:
		to = _over_land(to, dt)
	if to == global_position:
		return Vector3.ZERO  # у воды с ношей: дорога ещё ищется
	_root_t -= dt
	if _root_t <= 0.0:
		_root_t = 0.4
		_root = Dockside.off_pier(village, global_position, to) if village.has("port") else Vector3.INF
	if _root != Vector3.INF:
		to = _root
	_path_t -= dt
	# За движущейся целью путь пересчитывают не каждый кадр.
	if _path.is_empty() or G.flat(to - _path_to).length() > 0.6 and _path_t < _path_long - 0.35 or _path_t <= 0.0:
		if _road_us > G.us(6000) and G.player.active:
			# В этом кадре дорогу уже собирали другие: он идёт прежней, а своей спросит в следующем.
			if _path.is_empty():
				return Vector3.ZERO
			var go := (_path[0] - global_position) * Vector3(1, 0, 1)
			return go if go.length() > 0.05 else dir
		if G.flat(to - _path_to).length() > 1.5:
			_path_v = 0
			_snags.clear()
		_queued = false
		_path_to = to
		_path_t = 4.0 + float(seed_v % 10) * 0.1
		_path_long = _path_t
		var home_v: Dictionary = village if brain == null else G.folk.at(global_position, 80.0)
		var all := Route.yards(home_v, global_position) if not home_v.is_empty() else []
		var site: Array = Route.plot(home_v) if not home_v.is_empty() else []
		if brain == null and not site.is_empty() and Route.gap(site, global_position) < -0.12:
			_path.clear()
			_way = Route.leave(site, global_position)  # стены выросли вокруг: выбирается наружу
			_pause = 0.0
			return dir
		var more := Detour.near(global_position, to)
		var waits := false
		var lane := false  # впереди вход в шалаш: кто там первый, меняется быстро
		for r: Array in more:
			if r[5] == "ship":
				if Route.gap(r, to) < 0.1:
					to = Detour.stand(r, to, global_position)  # цель внутри остова: останавливается у борта
				if Route.gap(r, global_position) < -0.15:
					# Оказался между шпангоутами: выбирается наружу, а не топчется у киля.
					_way = Detour.leave(r, global_position)
					_gate = {}
					_exit = true
					_path.clear()
					_pause = 0.0
					return dir
			elif r[5] == "hut":
				# В шалаш и из него - через открытый торец, пригнувшись, а не сквозь лапник.
				var in_ := Route.gap(r, global_position) < -0.05
				var into := Route.gap(r, to) < -0.05
				if in_ == into:
					continue
				var e := Detour.mouth(r, global_position if into else to)
				if into:
					# Вход один на троих: лезут по очереди, остальные ждут снаружи в шаге друг за другом.
					var k := _ahead_at(e)
					lane = G.flat(e - global_position).length() < 6.0
					if k > 0:
						var out := ((e - (r[3] as Transform3D).origin) * Vector3(1, 0, 1)).normalized()
						to = e + out * 0.95 * k
						to.y = G.world.top(to.x, to.z)
						waits = G.flat(to - global_position).length() < 0.4
						continue
					if G.flat(e - global_position).length() > 0.6:
						to = e
						continue
				else:
					e += ((r[3] as Transform3D).basis.z if float(r[1]) >= float(r[2]) else (r[3] as Transform3D).basis.x) * 0.35 * float(seed_v % 3 - 1)  # и вылезают не в одну точку
				_way = PackedVector3Array([Vector3(to.x, G.world.top(to.x, to.z) + 0.03, to.z) if into else e])
				_gate = {}
				_exit = true
				_path.clear()
				_pause = 0.0
				return dir
		for r: Array in all if brain == null else []:
			if Route.gap(r, global_position) < -0.15 and Route.gap(r, to) > 0.0:
				# В чужом доме: гостил, стряпал или работал. Выходит в дверь, а не ломится сквозь стену.
				var g := _door_of(r)
				_way = Doorway.out(g, global_position) if not g.is_empty() and Doorway.inside(g, global_position) else Route.leave(r, global_position)
				if not _way.is_empty():
					_gate = g
					_path.clear()
					_pause = 0.0
					return dir
		if not home_v.is_empty():
			all.append_array(Route.stacks(home_v))
			all.append_array(Route.pens(home_v, global_position, to))
		all.append_array(more)
		# Со своим разумом идут не к делу, а к человеку: он может стоять внутри стройки или за изгородью. Заходят через проход, а нет его -
		# встают там, откуда его видно. Сами оказались внутри - выходят так же.
		var tail := PackedVector3Array()
		if brain != null:
			for r: Array in all:
				var in_ := Route.gap(r, global_position) < -0.02
				if r.size() > 5 and r[5] in ["ship", "hut"] or in_ == (Route.gap(r, to) < -0.02) or Route.clear(global_position, to):
					continue
				var e := Route.entry(r, global_position if in_ else to, to if in_ else global_position)
				if e.is_empty():
					continue
				if in_:
					if e[1]:
						_told = _asked
						_path = PackedVector3Array([e[0], to])
						_path_t = 1.6
						_path_long = _path_t
						return (_path[0] - global_position) * Vector3(1, 0, 1)
					continue
				if e[1]:
					tail.append(to)
				elif G.flat(to - G.player.global_position).length() > 3.0:
					continue  # издали смотрят только на игрока, а к лежанке, делу и костру подходят вплотную
				to = e[0]
				break
			if not home_v.is_empty():
				all.append_array(Detour.folk(home_v, all, global_position, to))
				if Detour.short:
					_path_t = 0.7
					_path_long = _path_t
		if G.flat(to - global_position).length() < 30.0 and all.any(func(r: Array) -> bool: return r.size() == 4 and Route.gap(r, to) < -0.02 and (Route.gap(r, global_position) >= -0.02 or _at_stall(home_v, to))):
			all.append_array(Route.posts(to))
			if Route.short:
				_path_t = 0.4  # столбы у цели ещё собирают: до них он дойти не успеет
				_path_long = _path_t
		_high = _high.filter(func(h: Array) -> bool: return float(h[1]) > Route._now())
		for h: Array in _high:
			all.append(h[0])
		if not _block.is_empty():
			if float(_block[1]) > Route._now():
				all.append(_block[0])
			else:
				_block.clear()
		_queued = waits
		_line = waits
		if lane:
			_path_t = 0.4 if waits else 0.9
			_path_long = _path_t
		if Pits.short:
			_path_t = minf(_path_t, 0.4)  # земля впереди ещё не промерена: дорогу прикинут снова, пока он не дошёл до края
			_path_long = _path_t
		_path_free = not tail.is_empty() or G.flat(to - _path_to).length() < 0.05
		_asked += 1
		if all.is_empty():
			_told = _asked
			_path = PackedVector3Array([to]) + tail
		else:
			# Преграда у самых ног, а прежней дороги нет: не ломится в неё, а стоит, пока поток не ответит. Это кадр-другой.
			if _path.is_empty() and Route.tight(global_position, to, all):
				_halt = 1.0
		if _told != _asked:
			# Дорогу ищет рабочий поток, а человек пока идёт прежней. Следы домов в списке больше никто не меняет.
			if _path.is_empty():
				_path = PackedVector3Array([to]) + tail
			var no := _asked
			var from := global_position
			var id := get_instance_id()
			var was := _path.slice(0, maxi(0, _path.size() - tail.size()))
			Mill.add(func() -> void: Person._routed.call_deferred(id, no, Route.steady(was, from, to, all) + tail), Mill.QUICK, Vector3.INF, false)
	elif _path.size() == 1 and brain != null:
		if _path_free:
			_path[0] = to  # путь свободен, а цель идёт: смотрит на неё саму
	if _halt > 0.0:
		_halt -= dt
		if _told != _asked and _halt > 0.0:
			_queued = true
			return Vector3.ZERO
		_halt = 0.0
		_queued = _line
	while _path.size() > 1 and (G.flat(_path[0] - global_position).length() < 0.55 or _rounded()):
		_path.remove_at(0)
		_aimed = Vector3.INF
	var go := (_path[0] - global_position) * Vector3(1, 0, 1)
	return go if go.length() > 0.05 else dir


var _asked := 0  # какую по счёту дорогу ищут
var _halt := 0.0  # сколько ещё стоит, пока ищут дорогу от стены, в которую он упёрся
var _line := false  # стоит ли в очереди у входа
var _told := 0  # какая уже известна: ответ на более старую не нужен


static func _routed(id: int, no: int, way: PackedVector3Array) -> void:
	var q := instance_from_id(id) as Person  # пока искали, он мог уйти совсем
	# За идущей целью спрашивают чаще, чем приходят ответы: чуть устаревшая дорога к почти тому же месту лучше прямой в стену.
	if q and no > q._told and not q._path.is_empty() and not way.is_empty() and G.flat(way[-1] - q._path_to).length() < 3.0:
		q._told = no
		q._path = way


var _bank := PackedVector3Array()  # повороты дороги в обход воды
var _bank_to := Vector3.INF
var _bank_t := 0.0
var _ahead_t := 0.0  # вода впереди только что была: пока дорога ищется, всю прямую заново не щупают
var _till := Vector3.ZERO  # сухое место за водой, до которого ищут обход


## Впереди вода. С ношей идут мостом, бродом или берегом, если выходит не длиннее трёх прямых путей, налегке - если почти по дороге.
## Отдаёт, куда идти сейчас. Своё же место - стоит и ждёт, пока дорога найдётся.
func _over_land(to: Vector3, dt: float) -> Vector3:
	_bank_t -= dt
	_ahead_t -= dt
	if G.flat(to - _bank_to).length() > 3.0:
		_bank.clear()
		_ahead_t = 0.0
		_bank_to = to
		_bank_t = minf(_bank_t, 0.0)
	if not _bank.is_empty():
		while not _bank.is_empty() and _turned_at(_bank[0], _bank.size() > 1 and Ford.decked(_bank[1])):
			_bank.remove_at(0)
		if not _bank.is_empty():
			return _bank[0]
		_bank_t = 2.0
		return to
	if _bank_t > 0.0 or _afloat or G.flat(to - global_position).length() < 5.0:
		return to
	var heavy := _load.visible
	if Ford.deep(to.x, to.z) or _ahead_t <= 0.0 and not Ford.crosses(global_position, to):
		_bank_t = 2.5 + float(seed_v % 10) * 0.1
		return to
	if _ahead_t <= 0.0:
		_ahead_t = 0.25
		_till = Ford.landing(global_position, to)
	var near := G.flat(_till - to).length() > 0.5  # далеко: обходят одну воду, а дальше снова прямо
	var way: Variant = Ford.ask(global_position, _till, 3.0 if heavy else 1.4, 120.0 if near else 0.0)
	if way == null:
		# Ищется: пока до воды далеко, идёт как шёл.
		var p := global_position + (to - global_position).normalized() * 2.5
		return global_position if heavy and Ford.deep(p.x, p.z) else to
	_bank = (way as PackedVector3Array).duplicate()
	_bank_t = 25.0
	# Дорогу вокруг воды ищут, не глядя на дома: поворот, что пришёлся на дом, выносят за стену, а то к нему не подойти.
	var at_v := G.folk.at(global_position, 80.0)
	for r: Array in Route.yards(at_v, global_position) if not at_v.is_empty() else []:
		for i in _bank.size() - 1:
			if Route.gap(r, _bank[i]) < 0.6:
				var o := Route.outside(r, _bank[i], 0.9)
				if not Ford.deep(o.x, o.z):
					_bank[i] = o
	# Дорога могла быть найдена для соседа: в начало не возвращается.
	# И заезд на мост не срезают: к середине настила напрямик сухо, а взойти на него сбоку нельзя.
	while _bank.size() > 1 and not Ford.crosses(global_position, _bank[1]) and (not Ford.decked(_bank[0]) and not Ford.decked(_bank[1]) or Ford._open(global_position, _bank[1])):
		_bank.remove_at(0)
	return _bank[0] if not _bank.is_empty() else to


## Пройден ли поворот. На мосту - только когда сам уже на досках: с берега в шаге от них дальше вели прямо к съезду, мимо моста.
## on - дальше шаг на мост: к его концу выходят точно, а не за метр, иначе ступали мимо, под бок настила.
func _turned_at(p: Vector3, on := false) -> bool:
	var far := G.flat(p - global_position).length()
	return far < (0.45 if on else 1.1) and (not Ford.decked(p) or Ford.decked(global_position) and global_position.y > G.water.level(global_position))


## Дорога наружу из дома с таким следом.
func _door_of(r: Array) -> Dictionary:
	var c := (r[3] as Transform3D).origin
	for d: Vector3 in G.folk.dwellings(village):
		if G.flat(d - c).length() < 2.6 and absf(d.y + 0.4 - global_position.y) < 1.7:
			return Doorway.of(village, d + Vector3(0, 0.4, 0))
	return {}


## У самого поворота дороги стоит игрок: вплотную к углу не подойти. Обошёл его и дальше путь свободен - угол пройден.
func _rounded() -> bool:
	var a := _path[0]
	var p := G.player
	if p.vehicle != null or absf(p.global_position.y - global_position.y) > 1.5 or G.flat(a - p.global_position).length() > ELBOW:
		return false
	var left := G.flat(_path[1] - global_position).length()
	return (G.flat(a - global_position).length() < 0.9 or left < G.flat(_path[1] - a).length()) and Route.clear(global_position, _path[1])


var _queued := false  # стоит у входа в шалаш и ждёт, пока влезут другие


## Сколько человек полезут в шалаш раньше него: кто ближе к входу e и сам идёт туда или уже лезет.
func _ahead_at(e: Vector3) -> int:
	var mine := G.flat(e - global_position).length()
	if mine > 6.0:
		return 0
	var n := 0
	for q in G.folk.people:
		if q == self or not is_instance_valid(q) or q._lying or q.dead or q.state != "walk" or not q.is_inside_tree() or absf(q.global_position.y - e.y) > 1.5:
			continue
		var d := G.flat(e - q.global_position).length()
		if not q._way.is_empty():
			n += int(d < 1.4 and mine < 2.5)  # уже лезет или вылезает
		elif d < mine and d < 6.0 and not q._path.is_empty() and G.flat(q._path[-1] - e).length() < 2.2:
			n += 1
	return mini(n, 3)


var _snags: Array = []  # где упирался по дороге к этой цели: [место, сколько раз]


## Который раз упёрся на этом самом месте. Дорога бывает и в сорок шагов: зацепился в начале, обошёл, зацепился в конце - это не тупик.
## Но кто цепляется без конца, тому всё равно не дойти.
func _snag() -> int:
	var n := 0
	for e: Array in _snags:
		n += int(e[1])
	for e: Array in _snags:
		if G.flat((e[0] as Vector3) - global_position).length() < 2.5:
			e[1] = int(e[1]) + 1
			return maxi(int(e[1]), 3 if n >= 7 else 0)
	_snags.append([global_position, 1])
	return 3 if n >= 7 else 1


## Упёрся и стоит: сперва ищет другую дорогу, в третий раз на том же месте кладёт ношу и отходит.
func _baffled() -> void:
	if not _bank.is_empty() and not Ford.decked(global_position):  # с моста не сворачивают: кругом вода
		_bank.clear()
		_bank_t = 20.0
	_path.clear()
	_told = _asked  # дорога, которую ещё ищут, ведёт туда же, где упёрся
	_path_t = 0.0
	_path_v = _snag()
	if _path_v >= 2 and (_stoop_by() or _near_enough() or _climb_out() or _squeeze_out()):
		return
	var f := Vector3(-sin(_yaw), 0, -cos(_yaw))
	if _path_v >= 3 and not _steps.is_empty():
		_path_v = 0
		_snags.clear()
		_block.clear()
		_drop_steps()
		_goal = global_position - f * 3.5
		state = "walk"
		_t = 5.0
		return
	var at := Transform3D(Basis(f.cross(Vector3.UP), Vector3.UP, -f), global_position + f * 0.95)
	_block = [[at.affine_inverse(), 0.7, 0.35, at], Route._now() + 9.0]
	_hand = -_hand


## Под лесами: поперечина над головой, а внизу между стойками свободно. Пригибается и проходит, а не бьётся в неё лбом.
func _stoop_by() -> bool:
	if _afloat or _deck_of != null or G.build.keels.is_empty() or _steps.is_empty() or _steps[0].has("track") or _steps[0].get("go", Vector3.INF) == Vector3.INF:
		return false
	var s: Dictionary = _steps[0]
	var p := global_position
	var on := ((s.go as Vector3) - p) * Vector3(1, 0, 1)
	var far := on.length() - (0.0 if s.get("lane", false) else float(s.r) * 0.7)
	if far < 0.5 or far > 7.0 or not Scaffold.close(p):
		return false
	on = on.normalized()
	for off: float in [0.0, 0.5, -0.5, 1.0, -1.0]:
		var to := p + on * far + on.cross(Vector3.UP) * off
		to.y = G.world.top(to.x, to.z) + 0.03
		if absf(to.y - p.y) < 1.3 and Person.fits(to) and Route.clear(p, to):
			_way = PackedVector3Array([to])
			_gate = {}
			_exit = true
			_pause = 0.0
			return true
	return false


## Место, куда шёл, занято: пень, валун, чужой штабель. До дела отсюда рукой подать - берётся за него здесь, а поворот обхода пропускает.
func _near_enough() -> bool:
	if _steps.is_empty() or _steps[0].has("track") or _steps[0].get("go", Vector3.INF) == Vector3.INF:
		return false
	var s: Dictionary = _steps[0]
	var gap := G.flat((s.go as Vector3) - global_position).length()
	if s.get("lane", false):
		if gap > 3.0 or _steps.size() < 2:
			return false
		_steps.pop_front()
		_on = false
		_left = 0.0
		return true
	if gap > float(s.r) + 0.8 or absf((s.go as Vector3).y - global_position.y) > 1.0 or Person.fits((s.go as Vector3) + Vector3(0, 0.05, 0)):
		return false
	s.r = gap + 0.1
	return true


var _form: Array = []
var _form_at := -100


## Пересекает ли взгляд самого человека, а не столбик столкновений вокруг него: тот шире ног и шеи, и вещь сбоку от человека было
## не выбрать. Чуть мимо тоже считается.
func shows(a: Vector3, b: Vector3) -> bool:
	var now := Engine.get_physics_frames()
	if now - _form_at > 6 or _form.is_empty():
		_form_at = now
		var m := G.people(_sk._name + "_far")
		var all := Limbs.known(m) if m != null else []
		if all.is_empty():
			_form_at = -100
			return true
		_form = Sight.shell(Limbs.cast(all, _sk.stance()))
	if _form.is_empty():
		return true
	var side := (b - a).cross(Vector3.UP).normalized() * 0.045
	var up := side.cross(b - a).normalized() * 0.045
	for off: Vector3 in [Vector3.ZERO, side, -side, up, -up]:
		if not Sight.cross(a + off, b + off, _form, _sk.global_transform).is_empty():
			return true
	return false


static var _body: CapsuleShape3D = null


## Поместится ли здесь человек в рост: не в прилавке, не в штабеле и не под низким настилом.
static func fits(p: Vector3) -> bool:
	if _body == null:
		_body = CapsuleShape3D.new()
		_body.radius = 0.28
		_body.height = 1.6
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = _body
	q.transform = Transform3D(Basis.IDENTITY, p + Vector3(0, 0.98, 0))
	q.collision_mask = G.LAYER_BUILD | G.LAYER_TREE | G.LAYER_VEHICLE
	return G.player.get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


## Ближайшее к p свободное место на земле. Нет такого - само p.
static func clear_spot(p: Vector3, far := 4.0) -> Vector3:
	if not G.terrain.loaded(p) or fits(p):
		return p
	var r := 0.7
	while r <= far:
		for i in 12:
			var a := i * TAU / 12.0
			var o := p + Vector3(cos(a), 0, sin(a)) * r
			o.y = G.world.top(o.x, o.z) + 0.05
			if absf(o.y - p.y) < 1.2 and G.world.water_level(o.x, o.z) < -900.0 and fits(o):
				return o
		r += 0.55
	return p


## Зажат со всех сторон - в прилавке, между ящиками: перелезает туда, где свободно, а не топчется там вечно. true - полез.
func _squeeze_out() -> bool:
	var p := global_position
	if _afloat or absf(G.world.top(p.x, p.z) - p.y) > 0.9:
		return false
	var open := 0
	for i in 8:
		var a := i * TAU / 8.0
		open += int(fits(p + Vector3(cos(a), 0.04, sin(a)) * 0.6))
	if open > 2:
		return false
	var o := clear_spot(p + Vector3(0, 0.04, 0), 3.4)
	if G.flat(o - p).length() < 0.4:
		return false
	_way = PackedVector3Array([o])
	_gate = {}
	_exit = true
	_pause = 0.0
	return true


const PIT := 0.75  # стенку выше этой сам не перепрыгнет


## Свалился в яму: находит, где край ниже и сверху ничто не мешает, и вылезает там, а не топчется у стенки. true - полез.
func _climb_out() -> bool:
	var p := global_position
	if _afloat or absf(G.world.top(p.x, p.z) - p.y) > 0.9:
		return false  # в воде, на полу или под сводом
	var shut := 0
	var best := PackedVector3Array()
	var bs := INF
	for i in 24:
		var a := i * TAU / 24.0
		var d := Vector3(cos(a), 0, sin(a))
		var way := PackedVector3Array()
		var y := p.y
		var out := false
		var steep := 0.0
		for k in 13:
			var q := p + d * (0.4 * (k + 1))
			q.y = G.world.top(q.x, q.z) + 0.04
			if out and q.y - y < 0.2:
				way.append(q)  # ещё шаг от края
				break
			steep = maxf(steep, q.y - y)
			y = q.y
			way.append(q)
			out = q.y - p.y > PIT
		if not out:
			continue
		shut += 1
		var cost := steep * 2.0 + way.size() * 0.12 + absf(way[-1].y - p.y) * 0.3
		if cost >= bs or way[-1].y - p.y > 4.0:
			continue
		var from := p + Vector3(0, 0.9, 0)
		var free := true
		for q in way:
			free = free and G.ray(from, q + Vector3(0, 0.9, 0), G.SOLID & ~G.LAYER_TERRAIN, [get_rid()]).is_empty()
			from = q + Vector3(0, 0.9, 0)
		if free:
			bs = cost
			best = way
	if shut < 20 or best.is_empty():
		return false  # не яма: с другой стороны и так выйдет
	_way = best
	_gate = {}
	_exit = true
	_pause = 0.0
	return true


var _gate: Dictionary = {}  # дорога из своей комнаты на улицу, см. Doorway
var _gate_t := 0.0
var _way := PackedVector3Array()  # отрезок через дверь и по лестнице: идёт по точкам
var _held := false  # дверь открыл сам - сам и закроет
var _ajar := -1  # какую
var _ajar_t := 0.0  # с: прошёл или передумал идти, а она ещё открыта
var _pause := 0.0


## Из своей комнаты на улицу и обратно - через дверь, а с верхнего этажа ещё и по лестнице. Возвращает, куда идти сейчас.
func _doorway(dir: Vector3) -> Vector3:
	var me := G.flat(global_position - home).length()
	var aim := global_position + dir
	var own := G.flat(_goal - aim).length() < 0.5  # идёт к месту, а не гонится и не убегает
	if me > 9.0 and (not own or G.flat(_goal - home).length() > 4.0):
		return dir
	if _gate_t < Ages.now() or _gate_home != home:
		_gate_t = Ages.now() + 0.01
		_gate_home = home
		_gate = Doorway.of(village, home)
	if _gate.is_empty():
		return dir
	aim.y = _goal.y if own else global_position.y
	var here := Doorway.inside(_gate, global_position)
	var there := Doorway.inside(_gate, aim)
	if here and there:
		return dir
	if there:
		var foot: Vector3 = _gate.way[-1]
		if G.flat(foot - global_position).length() > 0.8:
			return (foot - global_position) * Vector3(1, 0, 1)
		_way = Doorway.back(_gate)
	else:
		_way = Doorway.out(_gate, global_position)
	_pause = 0.0
	return dir


var _gate_home := Vector3.INF


## Шаг по дорожке через дверь: дверь открывает и закрывает за собой, игрока не толкает, а ждёт.
func _tread(dt: float, d: float) -> void:
	state = "walk"
	var to := _way[0] - global_position
	var flat := G.flat(to)
	var near := (G.player.global_position - global_position)
	_pause += dt
	if _talk > 0.0 or d < 0.9 and near.dot(to) > 0.0 and _pause < 5.0:
		_yaw = lerp_angle(_yaw, atan2(-near.x, -near.z), 1.0 - exp(-dt * 5.0))
		_face()
		_animate(dt, 0.0, d)
		return
	if d < 0.9:
		_past = 2.5
	var door: Vector3 = (_gate.f as Transform3D).origin if not _gate.is_empty() else Vector3.INF
	var by := door.distance_to(global_position)
	if _held and (_gate.is_empty() or int(_gate.door) != _ajar):
		_shut()  # свернул на другую дорогу: дверь за собой всё равно закрывает
	if by < 1.5 and not _held and _through(door):
		_held = Doorway.swing(_gate.door, true)
		_ajar = _gate.door
	elif by > 1.3 and _held and not _through(door):
		_shut()
	var pace := 0.8 if flat.length() < absf(to.y) * 0.3 else 3.0 if _angry > 0.0 or _scare > 0.0 else 1.35
	var sp := pace * _span
	if flat.length() > 0.12:
		_yaw = lerp_angle(_yaw, atan2(-to.x, -to.z), 1.0 - exp(-dt * 9.0))
	_face()
	velocity = Vector3.ZERO
	if to.length() > sp:
		global_position += to.normalized() * sp
		if to.length() > sp + pace * 0.05:
			_coast = to.normalized() * pace
	else:
		global_position = _way[0]
		_way.remove_at(0)
		if _way.is_empty():
			_exit = false
			_path_t = 0.0
		if _way.is_empty() and _goal == home:
			_t = 0.0  # пришёл домой: дальше по распорядку
		if _way.is_empty() and _held:
			get_tree().create_timer(0.6).timeout.connect(_shut)
	_over(dt, pace, d)
	_animate(dt, pace, d)


## Впереди ли ещё порог.
func _through(door: Vector3) -> bool:
	var a := global_position
	for q in _way:
		if Geometry3D.get_closest_point_to_segment(door, a, q).distance_to(door) < 0.4:
			return true
		a = q
	return false


func _exit_tree() -> void:
	if _held and is_instance_valid(G.build):
		_shut()  # ушёл совсем, а дверь за собой прикрыл


## Закрыть ту дверь, которую открыл, даже если дорога с тех пор другая.
func _shut() -> void:
	if _held:
		Doorway.swing(_ajar, false)
	_held = false
	_ajar_t = 0.0


static var _pens: Array[Vector3] = []  # загоны деревни, о которой спрашивали последней
static var _pens_of: Dictionary = {}
static var _pens_at := -1


## Где в деревне загоны. Участки перебирает первый, кто спросил, остальным ответ готов.
static func _pens_in(v: Dictionary) -> Array[Vector3]:
	var now := Engine.get_physics_frames()
	if now >= _pens_at or now < _pens_at - 30 or not is_same(_pens_of, v):  # загон ставят не каждый кадр: полсекунды помнит
		_pens_at = now + 30
		_pens_of = v
		_pens = []
		var done_: Array = v.get("done", [])
		for i in mini(done_.size(), (v.get("plots", []) as Array).size()):
			if done_[i] == "pen":
				_pens.append(G.vec(v.plots[i]))
	return _pens


## Загон обходят стороной, а не тычутся в жерди. Кому надо внутрь или наружу, перелезает.
func _past_pens(dir: Vector3) -> Vector3:
	var climb := false
	for at: Vector3 in _pens_in(village):
		var me := (global_position - at) * Vector3(1, 0, 1)
		var go := me + dir * Vector3(1, 0, 1)
		if me.length() > 30.0:
			continue
		if me.length() < 2.9 or go.length() < 2.9 or collision_mask != G.SOLID and me.length() < 4.3:
			climb = climb or me.length() < 4.4 and (go.distance_to(me) > 0.5 or collision_mask != G.SOLID)
			continue
		if not _path.is_empty():
			continue  # дорогу уже проложили и мимо загона, см. Route.pens: второй раз в сторону не тянет - а то прямо на угол дома напротив
		var way := go - me
		var mid := me + way * clampf(-me.dot(way) / maxf(way.length_squared(), 0.01), 0.0, 1.0)
		if mid.length() < 4.0 and me.dot(way) < 0.0:
			var side := way.cross(Vector3.UP).normalized()
			if side.dot(mid) < 0.0 or absf(side.dot(mid)) < 0.05 and seed_v % 2:
				side = -side
			dir = side * 4.7 - me
	if climb and collision_mask == G.SOLID and is_on_floor():
		velocity.y = 3.4
	collision_mask = G.SOLID & ~G.LAYER_BUILD if climb else G.SOLID
	return dir


## Есть ли тому, кто сейчас строит или носит на стройку, следующая ходка. Здесь это нужно там, где до обычного распорядка дело не доходит.
func _next_load(dt: float) -> bool:
	_t -= dt
	var c: Variant = village.get("crew")
	var h := G.sky.hour()
	if _t > 0.0 or guest or kid or not is_instance_valid(c) or h < 6.0 or h > 18.4 or h > 12.0 and h < 13.0 or Folk.storm() or not ((c as Crew).lays(self) or (c as Crew).short(self)):
		return false
	_t = 3.0
	_steps = (c as Crew).next(self)
	_on = false
	_left = 0.0
	return not _steps.is_empty()


## Пока идёт работа днём и не гроза, поручение выполняется до конца. Обычный дождь делу не помеха.
func _crew_ok() -> bool:
	if _steps[0].get("here", false):
		return true  # груз уже у борта: доделывают, даже если своя деревня далеко и спит
	var h := G.sky.hour()
	if (h > 5.8 and h < 20.0 and not Folk.storm() or _steps[0].get("late", false)) and village.get("crew") != null:
		return true
	_drop_steps()
	return false


var inbound := Vector3.INF  # вышел из-за угла: сперва дойти сюда, а уж потом за дело
var _in_t := 0.0
var _in_look := 0.0
var _in_for: Brain = null  # чьё это дело: сменилась воля - идти уже незачем


## Своя воля этого шага. Кого позвали издали, тот сперва доходит до места.
func _will(dt: float) -> Array:
	if state == "work" and brain is Mate and not (brain as Mate).riding():
		state = "idle"  # работает ли он сейчас, скажет само дело: от снятого или перебитого оставалась рука с молотком
	if inbound != Vector3.INF and _in_for != brain:
		inbound = Vector3.INF
	if inbound == Vector3.INF or brain.done:
		return brain.drive(self, dt)
	var v := Brain.to(self, inbound)
	_in_t += dt
	_in_look -= dt
	if _in_look < 0.0:
		_in_look = 1.0
		if v.length() > 3.0 and Rim.leap(global_position, inbound):
			global_position = inbound + Vector3(0, 0.1, 0)  # этого отрезка никто не видит
			reset_physics_interpolation()
			v = Vector3.ZERO
	if v.length() < 0.8 or _in_t > Comings.LATE:
		inbound = Vector3.INF
		_in_t = 0.0
		brain.bound = Vector3.INF
		return brain.drive(self, dt)
	brain.bound = inbound
	return [v.normalized(), Comings.STEP]


var _spent: Brain = null  # воля, что кончилась ещё в прошлый шаг: свой последний шаг ей дали


## Дело сделано: свой возвращается к распорядку, пришлый уходит, откуда пришёл.
func _free_will() -> void:
	var b := brain
	brain = null
	inbound = Vector3.INF
	state = "idle"
	_t = 0.0
	if b is Leaver:
		G.folk.people.erase(self)
		queue_free()
	elif b.ghost:
		depart(b.outward)


## Больше здесь не нужен: уходит ногами, а пропадает, когда его не видно.
func depart(out := false) -> void:
	if is_queued_for_deletion():
		return
	guest = true
	inbound = Vector3.INF
	if Leaver.wants(self):
		Leaver.send(self, out)
		return
	G.folk.people.erase(self)
	queue_free()


func _drop_steps() -> void:
	bearing = false
	Person.undo(_steps)
	Toil.clear(self)
	_steps.clear()
	_on = false
	_load.visible = false
	_take_up()
	state = "idle"
	_t = 0.0


## Отменить шаги. Об одной ноше помнят несколько шагов подряд, а вернуть её надо один раз: иначе из бревна выходило три.
## keep - эти шаги остаются в деле, и взятое для них не возвращают.
static func undo(list: Array, keep: Array = []) -> void:
	var was: Array[Callable] = []
	var all := keep + list
	for i in all.size():
		if not (all[i] as Dictionary).has("undo"):
			continue
		var u: Callable = all[i].undo
		if was.any(func(o: Callable) -> bool: return _alike(o, u)):
			continue
		was.append(u)
		if i >= keep.size():
			u.call()


## Движок считает равными и те вызовы, что привязаны к разным вещам, поэтому вещи сверяем сами.
static func _alike(a: Callable, b: Callable) -> bool:
	if a != b:
		return false
	var x := a.get_bound_arguments()
	var y := b.get_bound_arguments()
	return x.size() == y.size() and range(x.size()).all(func(i: int) -> bool: return is_same(x[i], y[i]))


## Место дела - сам штабель: встают у его края, а не посреди брёвен.
func _by_heap(s: Dictionary) -> void:
	var all := Route.stacks(village)
	for n: Node in G.tree.get_nodes_in_group("hurdle"):
		all.append(n.call("hurdle"))
	for r: Array in all:
		if not r.is_empty() and Route.gap(r, s.go) < 0.3 and absf((r[3] as Transform3D).origin.y - (s.go as Vector3).y) < 1.5:
			s.go = Detour.stand(r, s.go, global_position, 0.5)
			s.r = minf(float(s.r), 0.9)
			return


var _veer := 0.0  # на сколько отвернул от преграды
var _veer_t := 0.0


## Издали идёт без столкновений: стену, жердь, козлы, пень и всё, что выше ступни, щупает впереди лучом и обходит с одной стороны. Низкое
## перешагивает, см. _stand_up. Деваться некуда - идёт как шёл.
func _feel(dir: Vector3, dt: float) -> Vector3:
	_veer_t -= dt
	if _veer_t > 0.0:
		return dir.rotated(Vector3.UP, _veer)
	_veer_t = 0.2
	var end := _path[-1] if not _path.is_empty() else global_position + dir
	var left := G.flat(end - global_position).length() - 0.35
	if left < 0.3:
		_veer = 0.0
		return dir  # у самого места: к штабелю и к стене подходят вплотную
	if not _steps.is_empty() and _steps[0].get("go", Vector3.INF) != Vector3.INF and G.flat((_steps[0].go as Vector3) - global_position).length() < float(_steps[0].get("r", 1.0)) + 0.5:
		_veer = 0.0
		return dir  # вещь, к которой пришёл, - не преграда
	var c := global_position + Vector3(0, STEP + 0.12, 0)
	var way := (dir * Vector3(1, 0, 1)).normalized()
	if Dockside.pave(global_position + way * 1.2) > global_position.y + 0.3:
		_veer = 0.0
		return dir  # на причал и набережную влезают, а не идут вдоль стенки
	var mask := G.LAYER_VEHICLE if _afloat else G.LAYER_BUILD | G.LAYER_TREE | G.LAYER_VEHICLE
	# В воде по пояс низкий луч шёл под днищем стоящего на рейде судна, и брели сквозь корпус: щупают ещё и на уровне воды.
	var chest := global_position + Vector3(0, 1.0, 0) if _afloat or G.water.level(global_position) > global_position.y + 0.45 else Vector3.INF
	# Вброд обходит с той стороны, где мельче: вокруг чужой шлюпки его уводило на глубину с ношей на плече.
	var wet := G.water.level(global_position) - global_position.y if not _afloat else 0.0
	for near: float in [1.3, 0.55]:  # в закутке на шаг вперёд не видно прохода, а на полшага он есть
		for a: float in [0.0, 0.5, 1.0, 1.5, 2.1, -0.5, -1.0, -1.5, -2.1]:
			a *= signf(_hand)
			var far := minf(left, 2.0 if a == 0.0 and _veer != 0.0 and near > 1.0 else near)
			if G.ray(c, c + way.rotated(Vector3.UP, a) * far, mask, [get_rid()]).is_empty() and (chest == Vector3.INF or G.ray(chest, chest + way.rotated(Vector3.UP, a) * far, G.LAYER_VEHICLE, [get_rid()]).is_empty()) and (_afloat or not _ridge(way.rotated(Vector3.UP, a), far) and not _hole(way.rotated(Vector3.UP, a) * minf(far, 0.9))) and not (a != 0.0 and wet > 0.3 and _deeper(way.rotated(Vector3.UP, a) * 1.3, wet)):
				_veer = a
				if a != 0.0:
					_hand = signf(a)
					_veer_t = 0.4
				return dir.rotated(Vector3.UP, a)
	_veer = 0.0
	return dir


## Там глубже, чем переходят вброд, и глубже, чем здесь.
func _deeper(on: Vector3, here: float) -> bool:
	var p := global_position + on
	return G.water.level(p) - G.world.top(p.x, p.z) > maxf(0.95, here + 0.02)


## Впереди яма глубже, чем спрыгивают: котлован, погреб, чужой раскоп. Издали её не видят телом и съезжали бы на дно.
func _hole(on: Vector3) -> bool:
	var p := global_position + on
	return G.world.surface(p.x, p.z, global_position.y + 0.6) < global_position.y - 1.3 and G.water.level(p) < -900.0 and Dockside.pave(p) == -INF \
			and G.ray(p + Vector3(0, 0.6, 0), p - Vector3(0, 1.3, 0), G.LAYER_BUILD | G.LAYER_TERRAIN).is_empty()


## Впереди стенка выше шага, но ниже луча, а за ней снова низко: два ряда кладки (0.54) луч на 0.59 не видел, и шли сквозь неё. Пол и крыльцо не
## в счёт: за ними не обрывается, а с пола, на котором стоит, сходит свободно. Зовётся, когда подъём (_rise) уже снят: ступни на рельефе.
func _ridge(way: Vector3, far: float) -> bool:
	var p := global_position
	var low := p + Vector3(0, 0.2, 0)
	# Низкий пень той же высоты: луч из _feel проходил над ним, и в пень упирались до тех пор, пока не бросали ношу.
	if G.ray(low, low + way * far, G.LAYER_BUILD | G.LAYER_TREE, [get_rid()]).is_empty():
		return false
	var top := -INF
	for r: float in [0.25, 0.45, 0.65, 0.85, 1.05, 1.25, 1.5]:
		var at := p + way * r
		var h := G.ray(at + Vector3(0, STEP + 0.30, 0), at - Vector3(0, 1.2, 0), G.LAYER_BUILD | G.LAYER_TREE | G.LAYER_TERRAIN, [get_rid()])  # выше луча из _feel: верх вровень с ним не видел ни тот, ни этот
		var y: float = (h.position as Vector3).y if not h.is_empty() else -INF
		if top > -INF and y < top - 0.3:
			return true
		if r <= far and y > p.y + maxf(STEP, _rise + 0.15):
			top = maxf(top, y)
	return false


const VAIN := 25.0  # столько идёт к ноше или к стене, не приближаясь
var _near_of := {}  # к какому шагу идёт
var _near_n := 0  # сколько поворотов в обход воды осталось
var _near_min := 0.0
var _near_turns := 0
var _near_for := 0.0
var _near_path := INF  # сколько оставалось идти по дороге в обход домов, когда был к цели ближе всего
var _near_was := 0.0


## Идёт за ношей, а ближе не становится: топчется у порога или у воды. Счёт времени в пути (_left) там стоит, поэтому смотрят на
## само расстояние. Не выходит - бросает, и дело достаётся другому. Кому велено ждать долго (сходни, плот), тех не трогают.
func _toward(dt: float) -> void:
	if _steps.is_empty() or _on or brain != null or _talk > 0.0 or not alarm.is_empty():
		_near_of = {}
		return
	var s: Dictionary = _steps[0]
	if not s.get("do", "") in ["lift", "drop", "build"] or s.go == Vector3.INF or s.has("track") or s.has("ride") or s.has("here") or s.has("ramp") or s.has("high") or float(s.get("wait", 0.0)) >= 60.0 and not s.has("vain"):
		_near_of = {}
		return
	var far := G.flat((_bank[0] if not _bank.is_empty() else s.go as Vector3) - global_position).length()
	if not is_same(s, _near_of):
		_near_of = s
		_near_n = _bank.size()
		_near_turns = 0
		_near_min = far
		_near_for = 0.0
		_near_path = INF
		_near_was = 0.0
	elif _bank.size() != _near_n:
		_near_n = _bank.size()
		_near_min = far
		_near_turns += 1
		if _near_turns < 12:
			_near_for = 0.0  # прошёл поворот или нашёл обход; а кто ищет их без конца, тот не идёт
	elif far < _near_min - 1.0:
		_near_min = far
		_near_for = 0.0
	# В обход дома идут сперва прочь от цели: по прямой до неё всё дальше, а дороги осталось меньше. Мерили только прямую, и на полпути он бросал
	# ношу, хотя шёл верно.
	if _path.size() > 1:
		var road := G.flat(_path[0] - global_position).length()
		for i in _path.size() - 1:
			road += G.flat(_path[i + 1] - _path[i]).length()
		if road > _near_was + 1.5:
			_near_turns += 1  # дорогу нашли заново; кто ищет её без конца, тот не идёт
			if _near_turns < 12:
				_near_path = road
				_near_for = 0.0
		elif road < _near_path - 1.0:
			_near_path = road
			_near_for = 0.0
		_near_was = road
	_near_for += dt
	if _near_for < VAIN:
		return
	_near_of = {}
	if G.game.auto:
		print("    не дойти: %s №%d %s, стоит %s, цель %s, у двери %d, в обход %d" % [role, index, s.do, global_position.snappedf(0.1), (s.go as Vector3).snappedf(0.1), _way.size(), _bank.size()])
	if s.has("vain"):
		(s.vain as Callable).call()
	_drop_steps()


## Дорога кончилась в шаге от места: само оно в штабеле, под навесом, у борта, и ближе не подойти. Дело делают отсюда, а не кружат волчком
## вокруг последней точки.
func _at_end(s: Dictionary, to: Vector3) -> bool:
	if s.do in Toil.HARD or s.has("track") or _path.size() != 1 or _told != _asked or to.length() > float(s.r) + 1.4 or G.flat(_path_to - (s.go as Vector3)).length() > 0.7:
		return false
	var end := _path[0]
	return G.flat(end - (s.go as Vector3)).length() > 0.3 and G.flat(end - global_position).length() < 0.5 and G.flat(end - (s.go as Vector3)).length() > float(s.r) - 0.1


## Один шаг: дойти, поработать, закончить. Возвращает, куда идти.
func _follow(dt: float) -> Vector3:
	var s: Dictionary = _steps[0]
	if s.has("track") and not is_instance_valid(s.track):
		_drop_steps()  # зверь ушёл совсем
		return Vector3.ZERO
	if s.has("track"):
		s.go = (s.track as Node3D).global_position  # зверь на месте не стоит
		s.face = s.go
		if s.do == "aim" and (s.track as Creature).dead:
			_steps.pop_front()  # уже лежит, второй стрелы не нужно
			_on = false
			return Vector3.ZERO
	if s.has("ride"):
		_carry(s.get("carry", ""))
		state = "idle"
		_left = 1.0
		if (s.ride as Callable).call(self, dt):
			_steps.pop_front()
			_on = false
			_left = 0.0
		return Vector3.INF
	if not _on:
		if s.go == Vector3.INF and s.has("from") and s.do in Toil.HARD and not s.get("high", false) and G.flat((s.from as Vector3) - global_position).length() > 1.2 and not _sails():
			# Дело продолжают там же, где кончили прежний шаг, а его отвлекли - тревога, гроза: сперва возвращается.
			s.go = s.from
			s.r = 0.5
			s.ok = true
		if not s.has("ok"):
			s.ok = true
			var yard := Route.plot(village)
			if s.go != Vector3.INF and not s.has("track") and not yard.is_empty() and Route.gap(yard, s.go) < 0.55:
				s.go = Route.outside(yard, s.go)
			var hull := Detour.ship_at(s.go, 0.35) if s.go != Vector3.INF and not s.has("track") else []
			if not hull.is_empty():
				s.go = Detour.stand(hull, s.go, global_position)  # к судну подходят снаружи
			if s.do in ["lift", "drop", "saw"] and s.go != Vector3.INF and not s.has("track") and not _sails():
				_by_heap(s)
			var up := Dockside.ascents(village, global_position, s.go) if s.go != Vector3.INF and not s.has("track") and not s.get("ramp", false) else []
			if not up.is_empty():
				for i in range(up.size() - 1, -1, -1):
					_steps.push_front({"go": up[i], "r": 1.0, "do": "", "t": 0.0, "carry": s.get("carry", ""), "wait": 60.0, "ok": true, "fn": Callable()})
					if s.has("beast"):
						_steps[0].beast = s.beast  # тушу несут на плече всю дорогу
					if i == up.size() - 1:
						_steps[0].ramp = true
				s = _steps[0]
			elif s.go != Vector3.INF and not s.has("track") and not G.build.keels.is_empty() and _deck_of == null:
				# Мимо корпуса в лесах идут вокруг, а не между стойками.
				var lane := Scaffold.skirt(global_position, s.go)
				for i in range(lane.size() - 1, -1, -1):
					_steps.push_front({"go": lane[i], "r": 0.9, "lane": true, "do": "", "t": 0.0, "carry": s.get("carry", ""), "wait": 60.0, "ok": true, "fn": Callable()})
					if s.has("beast"):
						_steps[0].beast = s.beast  # тушу несут на плече всю дорогу
				s = _steps[0]
		_carry(s.get("carry", ""))
		state = "walk"
		var to: Vector3 = (s.go - global_position) * Vector3(1, 0, 1) if s.go != Vector3.INF else Vector3.ZERO
		if s.go != Vector3.INF:
			_goal = s.go
			# У штабеля тесно: до места шаг, а там уже стоят. Берут и кладут отсюда, а не толкутся туда-обратно.
			# Упёрся между двумя кучами в шаге от своей: дотягивается через неё, а не бросает дело.
			var crowded: bool = s.do in ["lift", "drop"] and (_crowd != Vector3.ZERO and to.length() < float(s.r) + 1.0 or _path_v > 0 and to.length() < float(s.r) + 1.5)
			# Прижали сбоку к перилам лестницы: ступает на неё отсюда, через нижний конец перил, а не держит за собой всю артель.
			crowded = crowded or s.has("foot") and _path_v > 0 and to.length() < float(s.r) + 0.9
			var under: bool = s.has("ramp") and s.go.y - global_position.y > 0.6  # под стенкой у самого всхода - ещё не наверху
			if (to.length() > float(s.r) or under) and not crowded and not (not under and _at_end(s, to)):
				if _bank.is_empty() and not (is_same(s, _near_of) and _near_for < 4.0):
					_left += dt  # в обход воды и пока цель приближается, идут, сколько нужно: до дальней лавки с ношей дольше сорока пяти секунд
				if _left < float(s.get("wait", 45.0)):
					return to
				# Не пробиться: если никто не видит ни его, ни цели, дальше считают, что дошёл. На виду ищет другую дорогу, а потом бросает.
				var blind := not s.has("wait") and Rim.leap(global_position, s.go)
				if not blind and not s.has("wait") and to.length() > float(s.r) + 1.5:
					s.lost = int(s.get("lost", 0)) + 1
					if int(s.lost) > 2:
						_drop_steps()
						return Vector3.ZERO
					_left = 0.0
					_baffled()
					return to if not _steps.is_empty() else Vector3.ZERO
				if blind and to.length() > float(s.r) + 3.0:  # а кому шага-другого не хватило, тот отсюда и дотянется
					var over := Brain.footing(s.go)
					global_position = Vector3(s.go.x, (over if over > G.world.top(s.go.x, s.go.z) + 0.05 else G.world.surface(s.go.x, s.go.z, minf(s.go.y, over) + 1.0)) + 0.1, s.go.z)
				elif s.do in Toil.HARD and to.length() > float(s.r) + 3.0:
					_drop_steps()  # махать за десять шагов от дела незачем
					return Vector3.ZERO
		if s.do in Toil.HARD:
			# Ещё шаг-другой, чтобы топор доставал до дерева, а не до воздуха перед ним.
			var gap := Toil.short(self, s)
			if gap < float(s.get("gap", 1e9)) - 0.05:
				s.gap = gap
				s.idle = 0.0
			s.idle = float(s.get("idle", 0.0)) + dt
			if float(s.idle) > 0.5:
				s.near = 9.0  # ближе не выходит: топтаться на месте незачем, дело делают отсюда
			if gap > 0.0 and float(s.get("near", 0.0)) < 2.2 and not s.get("high", false):  # с лесов за край не шагают
				s.near = float(s.get("near", 0.0)) + dt
				var on := ((s.face as Vector3) - global_position) * Vector3(1, 0, 1)
				# Половицу и печь кладут через низкую стену: за ней уже дом, внутрь стройки не ступают.
				var yard := Route.plot(village) if s.do == "build" else []
				if yard.is_empty() or Route.gap(yard, global_position + on.limit_length(0.3)) > 0.3:
					return on
			if not Toil.begin(self, s):
				_drop_steps()
				return Vector3.ZERO
		_put_by(s)
		_on = true
		_began = global_position
		_left = float(s.get("left", s.t))
		_work = 0.0
		_beat_t = 0.0
		_struck = 0.0
		return Vector3.ZERO
	if s.do in Toil.HARD and not s.get("high", false) and G.flat(global_position - _began).length() > 1.2 and not _sails():
		# Оттеснили или отвлекли посреди работы: махать здесь не по чему, возвращается и доделывает.
		_on = false
		s.left = maxf(0.6, _left)
		_left = 0.0
		s.erase("near")
		if not s.has("track"):
			s.go = _began
			s.r = 0.5
			s.ok = true
		Toil.clear(self)
		return Vector3.ZERO
	state = "work"
	if s.has("face") and G.flat((s.face as Vector3) - global_position).length() > 0.3:  # у самых ног не на что поворачиваться: голова шла бы кругом
		var f: Vector3 = s.face - global_position
		var off := absf(angle_difference(_yaw, atan2(-f.x, -f.z)))
		if s.do in Toil.HARD or off > 0.35:
			s.turns = true
		elif off < 0.05:
			s.turns = false
		if s.get("turns", true):  # толкнули соседи - не доворачивается за каждым толчком
			_yaw = lerp_angle(_yaw, atan2(-f.x, -f.z), 1.0 - exp(-dt * 8.0))
	_left -= dt
	var end := _left <= 0.0
	if s.do in Toil.HARD:
		_struck += dt
		if _struck > 1.15:
			_struck = 0.0
			if not Toil.beat(self, s) and not end:
				if s.has("each"):
					end = (s.each as Callable).call()  # шаг сам знает, что считать концом
				if not end:
					_drop_steps()  # бить больше нечего
					return Vector3.ZERO
	if s.has("each"):
		_beat_t += dt
		if _beat_t > 1.15:
			_beat_t = 0.0
			end = end or (s.each as Callable).call()
	if end:
		Toil.clear(self)
		if s.do == "dig":
			Toil.scar(global_position + Vector3(-sin(_yaw), 0, -cos(_yaw)) * 1.0, str(s.get("soil", "dirt")))
		_steps.pop_front()
		_on = false
		_left = 0.0
		if (s.fn as Callable).is_valid():
			(s.fn as Callable).call()
		if _steps.is_empty():
			_carry("")
			state = "idle"
			_t = 0.0
		elif _steps[0].go == Vector3.INF:
			_steps[0].from = global_position
	return Vector3.ZERO


## Работает на судне: место дела уходит вместе с палубой.
func _sails() -> bool:
	return brain is Mate and is_instance_valid((brain as Mate).ship)


var _began := Vector3.ZERO  # где взялся за дело
var _stand := Vector3.INF  # где стоит на палубе, пока слушает, в осях судна


## Слушает, стоя на палубе: судно идёт дальше, и он с ним, а не остаётся висеть над водой за кормой.
func _aboard_still(on_deck: bool) -> bool:
	var s: Variant = brain.get("ship") if brain else null
	if not is_instance_valid(s) or not s is Vehicle or (s as Vehicle).lost:
		return false
	var v: Vehicle = s
	if _stand == Vector3.INF:
		if not on_deck or global_position.distance_to(v.global_position) > v._len * 0.5 + 3.0:
			return false
		_stand = v.to_local(global_position)
	global_position = v.global_transform * _stand
	velocity = Vector3.ZERO
	_placed = true
	return true


## С какой скоростью переставляет ноги тот, чьё место задано: по сходням идёт, на плоту стоит.
func _riding(sp: float) -> float:
	return float(_steps[0].get("pace", 0.0)) if not _steps.is_empty() and _steps[0].has("ride") else sp


const HOLDS: Array[String] = ["", "lift", "drop", "wait", "aim"]  # эти дела делают с ношей в руках
var _laid: MeshInstance3D = null  # ноша лежит рядом, пока руки заняты, см. _put_by


## Взялся за дело - ношу кладут рядом: с бревном на плече молотком не стучат. Кончил или отвлёкся - берёт снова, см. _carry.
func _put_by(s: Dictionary) -> void:
	if not _load.visible or bearing or s.do in HOLDS or str(s.get("carry", "")) in ["beast", "cannon"]:
		return
	_load.visible = false
	if _load.mesh == null or global_position.distance_squared_to(G.player.global_position) > 2025.0:
		return
	# Длинное ложится сбоку и назад: впереди то, над чем работает.
	var a := Transform3D(_load.transform.basis, Vector3.ZERO) * _load.mesh.get_aabb()
	var at := Vector3.INF
	var tilt := 0.0  # на склоне длинное лежит по склону
	var mask := G.LAYER_BUILD | G.LAYER_TREE | G.LAYER_VEHICLE | G.LAYER_TERRAIN
	for x: float in [1.0, -1.0, 0.0]:
		var o := Vector3(x * (0.42 + a.size.x * 0.5), 0, a.size.z * 0.5 - 0.45 if x != 0.0 else a.size.z * 0.5 + 0.35)
		var top := to_global(o + Vector3(0, 0.7, 0))
		if x != 0.0 and not G.ray(global_position + Vector3(0, 0.5, 0), top - Vector3(0, 0.2, 0), mask, [get_rid()]).is_empty():
			continue
		var h := G.ray(top, top - Vector3(0, 1.6, 0), mask, [get_rid()])
		if h.is_empty():
			continue  # край лесов
		at = to_local(h.position)
		var ends := [0.0, 0.0]
		for i in 2 if a.size.z > 1.2 else 0:
			var e := to_global(o + Vector3(0, 1.0, (i - 0.5) * a.size.z * 0.8))
			var g := G.ray(e, e - Vector3(0, 2.2, 0), mask, [get_rid()])
			ends[i] = to_local(g.position).y if not g.is_empty() else at.y
		if absf(ends[1] - ends[0]) < 0.9 and a.size.z > 1.2:
			tilt = -atan2(ends[1] - ends[0], a.size.z * 0.8)
			at.y = maxf(at.y, (ends[0] + ends[1]) * 0.5)
		break
	if at == Vector3.INF:
		return
	_laid = MeshInstance3D.new()
	_laid.mesh = _load.mesh
	_laid.material_override = _load.material_override
	Shade.cast(_laid, true)
	add_child(_laid)
	_laid.transform = Transform3D(Basis(Vector3.RIGHT, tilt), at) * Transform3D(_load.transform.basis, -Vector3(a.get_center().x, a.position.y, a.get_center().z))
	if not _sails():
		var stay := _laid.global_transform
		_laid.top_level = true  # поворачивается работник, а не то, что он положил
		_laid.global_transform = stay


## Снова в руки или уже пошло в дело.
func _take_up() -> void:
	if _laid:
		_laid.queue_free()
		_laid = null


## Ноша на плече или в руках.
func _carry(kind: String) -> void:
	_take_up()
	_load.visible = kind != ""
	if kind != "beast" and _prey and kind != _armful:
		_prey.queue_free()
		_prey = null
		_armful = ""
	if kind == "":
		return
	if Burden.in_hand(kind):
		if _armful != kind:
			_armful = kind
			_prey = Burden.armful(kind)
			_load.mesh = null
			_load.add_child(_prey)
			_load.transform = Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(0.27, 1.44, 0.0)) if Burden.is_long(kind.get_slice(":", 1)) else Transform3D(Basis.IDENTITY, Vector3(0, 0.88, -0.46))
			_load.position.y += _hop
		return
	if kind == "beast":
		_shoulder(_steps[0].beast)
		_load.position.y += _hop
		return
	if kind in Beach.CARRY:
		if _load.mesh != Beach.mesh(kind):
			Beach.bear(self, kind)
			_load.position.y += _hop
		return
	_bear(kind)
	_load.position.y += _hop


var slain: Node3D = null  # от чьей руки погиб
var poles := 0  # несёт носилки: 1 - передний, -1 - задний
var _prey: Node3D = null
var _armful := ""  # что за охапка в руках, см. Burden.hand


## Туша на плече в свою величину: брюхом на плече, ноги свисают.
func _shoulder(st: Dictionary) -> void:
	_load.mesh = null
	_load.transform = Transform3D(Basis.IDENTITY, Vector3(0.16, 1.50, 0.04))
	if _prey:
		return
	_prey = Creature.prop(st.kind, st.get("bare", false), float(st.get("meat", 1)) / Remains.full(st.kind))
	_load.add_child(_prey)
	var m: Dictionary = G.meta.animals[st.kind]
	var k := minf(1.0, 1.35 / float(m.len)) * float(st.get("grown", 1.0))
	_prey.scale = Vector3.ONE * k
	_prey.rotation = Vector3(0.10, 0.12, -0.25)
	_prey.position = Vector3(0.06, -float(m.h) * k * 0.80, 0.10)


func _bear(kind: String) -> void:
	if kind == "carcass":
		_load.mesh = G.mesh("meat")
		_load.transform = Transform3D(Basis.from_scale(Vector3.ONE * 2.2), Vector3(0.05, 1.42, 0.12))
		return
	if kind == "cannon":
		# Пушку катят перед собой на её колёсах.
		_load.mesh = G.mesh("f_cannon")
		_load.transform = Transform3D(Basis.IDENTITY, Vector3(0, 0, -1.25))
		return
	# Несёт ровно то, что взял: длинное на плече, остальное перед собой.
	if kind == "sandbag":
		# Мешок носят на плече.
		_load.mesh = G.mesh(kind)
		_load.transform = Transform3D(Basis(Vector3.UP, PI * 0.5) * Basis(Vector3.RIGHT, 0.14), Vector3(0.27, 1.40, 0.03))
		return
	var s := SitePile.size_of(kind)
	var as_ := SitePile.look(kind)
	_load.mesh = as_[0]
	if s.x > 1.2:
		var k := Vector3(minf(1.0, 2.9 / s.x), 0.85, 0.85)
		_load.transform = Transform3D(Basis(Vector3.UP, PI * 0.5) * Basis.from_scale(k) * (as_[1] as Transform3D).basis, Vector3(0.27, 1.50, 0.0))
	else:
		var k := minf(1.0, 0.62 / maxf(s.x, s.z))
		_load.transform = Transform3D(Basis.IDENTITY, Vector3(0, 1.0, -0.26 - s.z * k * 0.5)) * Transform3D(Basis.from_scale(Vector3.ONE * k), Vector3.ZERO) * (as_[1] as Transform3D)


## Поручение артели: бросить своё и взяться.
func assign(steps: Array) -> void:
	_drop_steps()
	_get_up()
	_steps = steps
	_left = 0.0


## Помахать рукой.
func wave() -> void:
	_wave = 1.6


func _plan() -> void:
	if role == "hunter" and _steps.is_empty():
		var prey := Trapper.first(self)
		if not prey.is_empty():
			if _lying:
				_get_up()
			_steps = prey
			_on = false
			_left = 0.0
			return
	if _t > 0.0:
		return
	_t = G.rng.randf_range(6.0, 14.0)
	var h := G.sky.hour() + float(seed_v % 10) * 0.08
	if h > 22.0 or h < 5.8:
		if state == "sleep":
			return
		var bed := _bed_time()
		# Кровать бывает и дальше от середины дома: подошёл к ней вплотную, а его уводило обратно к порогу, и так до утра.
		var by := _bunk().origin
		if global_position.distance_to(bed) < 2.5 or G.flat(by - global_position).length() < 0.9 and absf(by.y - global_position.y) < 1.6 or Rim.leap(global_position, bed):
			state = "sleep"
		else:
			_go(bed)
		return
	if state == "sleep":
		state = "idle"
		_get_up()
	if _own != Vector3.INF and _roofed(_own):
		home = _own  # свой дом готов: погостил у соседей - и домой
		_own = Vector3.INF
	var afar: Variant = village.get("crew")
	if _steps.is_empty() and is_instance_valid(afar) and (afar as Crew).over.holds(self):
		# Уплыл с артелью за добычей: ни обед, ни дом, ни другое дело его сейчас не зовут.
		_steps = (afar as Crew).over.next(self)
		_on = false
		_left = 0.0
		_t = 1.0
		return
	var storm := Folk.storm()
	var yard: Variant = village.get("crew")
	if _steps.is_empty() and not storm and not (is_instance_valid(yard) and h < 18.6 and (yard as Crew).lays(self)):  # кому сейчас класть, того к котлу не зовут: стряпают другие
		_steps = Kitchen.village(self)
		if not _steps.is_empty():
			if _lying:
				_get_up()
			_on = false
			_left = 0.0
			return
	# Дома: завтрак, обед, вечер после костра и гроза. Кто-то у печи, кто-то за столом, остальные на половике.
	if storm or (h < 7.4 or h > 20.2 or h > 12.0 and h < 13.0 and seed_v % 3 != 0) and str(village.style) != "tent":
		var spot := _at_home()
		if spot.is_empty() and storm:
			spot = _on_floor()
		if spot.is_empty():
			pass
		elif global_position.distance_to(spot.p) > 0.9 and global_position.distance_to(home) > 1.9:
			_go(spot.p)
			return
		else:
			if global_position.distance_to(spot.p) > 0.25:
				if not _slide(spot.p):
					return  # до места ещё пара шагов
				global_position = spot.p
				reset_physics_interpolation()
			_yaw = spot.yaw
			state = spot.do
			_deed = "cook" if spot.do == "work" else ""  # у печи помешивают в котле, а не бьют молотком
			if spot.do == "sit" and (not storm or seed_v % 3 == G.sky.day() % 3):
				dine(14.0)
			_t = G.rng.randf_range(9.0, 20.0)
			return
	if h > 18.6:
		# У каждого своё место в кругу: по порядку, через одного, чтобы сидели ровно и не друг в друге.
		var i := 0
		for q in G.folk.people:
			if q == self:
				break
			i += int(is_instance_valid(q) and q.village == village and not q.guest)
		var c := Vector3.ZERO
		for k in 14:
			var a := float(village.a0) + ((i + k) * 5 % 14) * TAU / 14.0 + (i / 14) * 0.22
			c = village.fire + Vector3(cos(a), 0, sin(a)) * (2.2 + 0.95 * (i / 14))
			if _vacant(c):
				break
		if G.flat(global_position - c).length() > 0.8:
			_go(c)
		else:
			if state != "sit" and h < 20.0:
				dine(20.0)  # ужинают у общего огня
			state = "sit"
			_yaw = atan2(-(village.fire.x - global_position.x), -(village.fire.z - global_position.z))
		return
	var crew: Crew = village.get("crew")
	if crew and (role in ["builder", "hunter", "smith", "farmer"] and (role != "farmer" or not (village.queue as Array).is_empty() and G.rng.randf() < 0.5) or crew.lays(self) or crew.short(self)):
		_steps = crew.next(self)
		if not _steps.is_empty():
			_on = false
			_left = 0.0
			return
		_t = minf(_t, 4.0)
	_steps = G.folk.beach.next(village, self)
	if not _steps.is_empty():
		_on = false
		_left = 0.0
		return
	if kid or G.rng.randf() < 0.22:
		var a := G.rng.randf() * TAU
		_go(village.fire + Vector3(cos(a), 0, sin(a)) * G.rng.randf_range(3.0, 10.0))
		return
	var post := Toil.place(self)
	if not post.is_empty():
		_go(post.at)
		_post = post.face
		return
	# Поля, кузницы или воды нет - и махать нечем: ходит по деревне, смотрит, как строят.
	var site: Vector3 = village.get("site", Vector3.INF)
	var j: Vector3 = site if role == "builder" and site != Vector3.INF else job if role in ["trader", "hunter"] else village.fire + (job - (village.fire as Vector3)) * 0.4
	_go(j + Vector3(G.rng.randf_range(-1.8, 1.8), 0, G.rng.randf_range(-1.8, 1.8)))


## По комнате к самому месту - к кровати, к стулу - идёт, а не прыгает. true - уже там или никто не видит.
func _slide(p: Vector3) -> bool:
	if G.flat(p - global_position).length() < 0.3 or Rim.leap(global_position, p):
		return true
	_way = PackedVector3Array([p])
	_gate = {}
	_exit = false
	_pause = 0.0
	state = "walk"
	_t = 0.0
	return false


## На его месте уже лежат: берёт первое свободное в доме, хоть бы и до своего. Искали только дальше, и двое на последнем ложились друг в друга.
func _find_slot() -> void:
	if _slot < 0 or not _slept_on(_bunk().origin):
		return
	var was := _slot
	for i in _beds():
		_slot = (was + 1 + i) % _beds()
		if not _slept_on(_bunk().origin):
			return
	_slot = was


## Кровать в двух шагах: подходит к ней и только потом ложится. true - ещё идёт.
func _to_bed(d: float) -> bool:
	if d > 45.0 or lodging != null:
		return false
	if brain == null:
		_find_slot()  # место заняли, пока шёл: идёт сразу к свободному, а не ложится, где об этом узнал
	var bed := _bunk().origin
	var far := G.flat(bed - global_position).length()
	if far < 0.9 and absf(bed.y - global_position.y) < 1.6 or Rim.leap(global_position, bed):
		_abed = 0
		_abed_far = INF
		return false
	# Бросает, только если не становится ближе: будила ночью тревога - и пятый раз ложился на улице, хотя до постели было два шага.
	_abed = 0 if far < _abed_far - 0.3 else _abed + 1
	_abed_far = far
	if _abed > 4:
		_abed = 0
		_abed_far = INF
		if G.game.auto:
			print("    до постели не дойти: %s №%d, стоит %s, постель %s, место %d, дом %s" % [pname, index, global_position.snappedf(0.1), bed.snappedf(0.1), _slot, home.snappedf(0.1)])
		return false  # никак не дойти
	var g := Doorway.of(village, home)
	if not g.is_empty() and not Doorway.inside(g, global_position) and Doorway.inside(g, Vector3(bed.x, home.y, bed.z)):
		# Ещё на улице или на другом этаже: сперва через дверь.
		_gate = g
		_gate_home = home
		_way = Doorway.back(g)
		_pause = 0.0
		state = "walk"
		_t = 0.0
		return true
	if far > 9.0:
		state = "idle"
		_go(bed)
		return true
	return not _slide(Vector3(bed.x, global_position.y, bed.z))


var _abed_far := INF
var _late_t := 0  # сколько раз лёг бы дальше шага от постели
var _abed := 0  # сколько раз подряд не дошёл до кровати


## У двери не пускает косяк: входит по дорожке, как всегда. Двери нет или никто не видит - уже дома.
func _enter_home() -> void:
	var g := Doorway.of(village, home)
	if g.is_empty() or Rim.hidden(global_position) or Doorway.inside(g, global_position):
		state = "sleep"
		return
	_gate = g
	_gate_home = home
	_way = Doorway.back(g)
	_pause = 0.0


## Грозу пережидают сидя, лицом к середине: в чуме и там, где ни стула, ни половика.
func _on_floor() -> Dictionary:
	var a := _before(home) * 2.1 + 0.5
	return {"p": home + Vector3(cos(a) * 0.75, -0.34 if str(village.style) == "tent" else -0.30, sin(a) * 0.75), "yaw": atan2(cos(a), sin(a)), "do": "sit"}


## Своё место в доме: {p, yaw, do}. Пусто - дома нет или он пустой.
func _at_home() -> Dictionary:
	var me := 0
	for q in G.folk.people:
		if q == self:
			break
		if q.village == village and q.home == home:
			me += 1
	if me == 1:
		for f in G.fires.list:
			if (f.kind == "stove" or f.flue > 0.0) and f.global_position.distance_to(home) < 4.5 and absf(f.global_position.y - home.y) < 1.7:
				var out := -f.global_basis.z
				return {"p": Vector3(f.global_position.x, f.global_position.y + 0.02, f.global_position.z) + out * 1.05, "yaw": atan2(out.x, out.z), "do": "work"}
	for id in G.build.structure.near(home, 4.0):
		var q: Build.Piece = G.build.parts.get(id)
		if q == null or absf(q.xf.origin.y - home.y) > 1.7:
			continue
		if (me == 0 or me > 1) and q.item in ["chair", "bench"]:
			var f := q.xf.basis.z
			var at := q.xf.origin - Vector3(0, q.size.y * 0.5 - 0.10, 0)
			if _vacant(at):
				return {"p": at, "yaw": atan2(f.x, f.z), "do": "sit"}
		if me > 1 and q.item == "rug":
			for k in 3:
				var a := (me + k) * 2.1
				var at := q.xf.origin + Vector3(cos(a), 0.02, sin(a)) * 0.45
				if _vacant(at):
					return {"p": at, "yaw": a, "do": "sit"}
	return {}


## Не сидит ли здесь уже кто-то другой.
func _vacant(p: Vector3) -> bool:
	return not G.folk.people.any(func(q: Variant) -> bool: return is_instance_valid(q) and q != self and q.state in ["sit", "work"] and absf(q.global_position.x - p.x) < 0.5 and absf(q.global_position.z - p.z) < 0.5 and absf(q.global_position.y - p.y) < 1.4)


var _lying := false
var _indoors := false
var lodging: Variant = null  # своё место для сна, если оно не дома: шалаш, гамак
var hearth := Vector3.INF  # из отряда, а ночует у себя дома в деревне: см. Lodger
var tied := false:  # руки связаны: см. Convoy
	set(on):
		tied = on
		if not on and _cord:
			# Развязали лежачего: позу ему уже не считают, и верёвка так и висела бы над ним.
			_cord.get_parent().queue_free()
			_cord = null
var tray := false  # несёт миску и кружку перед собой
var rolled := false  # на этом месте кровати нет: стелет свою лежанку


var _own := Vector3.INF  # свой дом, пока ночует у соседей
var _pad: MeshInstance3D = null  # подстилка, если кровати не досталось
var _lids: MeshInstance3D = null
var _hat: MeshInstance3D = null

const ROOM := 4  # сколько человек ложится в одном доме


## В чуме - трое: четвёртому пришлось бы лечь ногами наружу.
func _beds() -> int:
	return 3 if str(village.style) == "tent" else ROOM


## Есть ли над этим местом крыша: дом стоит и не строится.
func _roofed(at: Vector3) -> bool:
	if village.has("site") and not (village.queue as Array).is_empty() and G.flat((village.site as Vector3) - at).length() < 1.5 and (village.done as Array)[-1] != "annex":
		return false
	if str(village.style) == "tent":
		return true
	var walls := 0
	for id in G.build.structure.near(at, 4.5):
		var q: Build.Piece = G.build.parts.get(id)
		if q and q.xf.origin.y > at.y + 0.6 and q.fix != "bed":
			walls += 1
			if walls >= 12:
				return true
	return false


func _refuge() -> Dictionary:
	var lost: Dictionary = village.get("lost", {})
	for k: String in lost:
		if (lost[k] as Dictionary).has("beds") and not (lost[k].beds as Array).is_empty() and G.flat(home - G.vec(lost[k].at)).length() < 1.2:
			return lost[k]
	return {}


var _slot := -1  # которое место в доме моё
var _slot_at := Vector3.INF  # и в каком доме


## Один ли это дом: место в нём у хозяина и у гостя записано с разницей в волосок.
static func _same_home(a: Vector3, b: Vector3) -> bool:
	return G.flat(a - b).length_squared() < 0.36 and absf(a.y - b.y) < 1.0


## Уже лежит ли кто-то там, где собрался лечь.
func _slept_on(p: Vector3) -> bool:
	return G.folk.people.any(func(q: Variant) -> bool: return is_instance_valid(q) and q != self and (q as Person)._lying and absf((q as Person).global_position.y - p.y) < 0.6 and G.flat((q as Person).global_position - p).length() < 0.5)


## Которое по счёту место в доме занимает: кровать, лежанка, стул. Занял - держит, пока живёт здесь: придёт ночевать сосед - хозяева
## и те, кто уже лёг, не сдвигаются.
func _before(at: Vector3) -> int:
	if _slot >= 0 and _slot < _beds() and _same_home(_slot_at, at):
		return _slot
	var taken := {}
	for q in G.folk.people:
		if q != self and is_instance_valid(q) and q.village == village and _same_home(q.home, at) and _same_home(q._slot_at, at):
			taken[q._slot] = true
	_slot = 0
	while taken.has(_slot):
		_slot += 1
	_slot_at = at
	return _slot


## Куда идти спать: к себе, а если дом ещё строят или его нет - к соседям, пока у них есть место на полу. Иначе - к общему огню.
func _bed_time() -> Vector3:
	if lodging != null or not _refuge().is_empty() or _roofed(home) and _before(home) < _beds():
		return home
	var best := Vector3.INF
	var bs := 1e9
	for d: Vector3 in G.folk.dwellings(village):
		var at := d + Vector3(0, 0.4, 0)
		if at == home or not _roofed(at):
			continue
		var n := 0
		for q in G.folk.people:
			if q != self and is_instance_valid(q) and q.village == village and G.flat(q.home - at).length() < 0.6 and absf(q.home.y - at.y) < 1.0:
				n += 1
		var s := n * 20.0 + at.distance_to(home)
		if n < _beds() and s < bs:
			bs = s
			best = at
	if best != Vector3.INF:
		if _own == Vector3.INF:
			_own = home
		home = best
		return home
	return _bunk().origin


## Где спать: своя кровать, подстилка на полу рядом с ней, а если дома нет - у общего огня. В своих странствиях - где остановился.
func _bunk() -> Transform3D:
	_padded = false
	_hat_at = Vector3.INF
	if lodging != null:
		_padded = rolled
		return lodging
	if brain != null and hearth == Vector3.INF:
		_padded = true
		return _on_ground(global_position, _yaw)
	var r := _refuge()
	var me := _before(home)
	if not r.is_empty():
		var some: Array = r.beds
		var b := G.arr_xf(some[me % some.size()])
		_padded = me >= some.size()
		return b if me < some.size() else b.translated(b.basis.x * 0.9 * (me / some.size()))
	if not _roofed(home) or me >= _beds():
		var n := 0
		for q in G.folk.people:
			if q == self:
				break
			n += int(is_instance_valid(q) and q.village == village)
		_padded = true
		var a := float(village.a0) + n * TAU / 7.0
		var far := 2.9 + 1.3 * floorf(n / 7.0)
		return _on_ground(village.fire + Vector3(cos(a), 0, sin(a)) * far, -a)
	var beds: Array[Build.Piece] = []
	var tent := str(village.style) == "tent"
	for id in G.build.structure.near(home, 4.5):
		var q: Build.Piece = G.build.parts.get(id)
		if q and q.fix == "bed" and absf(q.xf.origin.y - home.y) < 1.7 and (not tent or G.flat(q.xf.origin - home).length() < 1.6):
			beds.append(q)  # своего этажа: у соседей снизу и сверху кровать на том же месте. А в чуме и своего чума: до соседнего пять метров
	if beds.is_empty():
		_padded = true
		return Transform3D(Basis(Vector3.UP, float(seed_v % 6)), home + Vector3(0.7 * me, -0.3, 0))
	beds.sort_custom(func(a: Build.Piece, b: Build.Piece) -> bool: return a.size.y > b.size.y)  # сперва кровать, потом лежанки
	if me < beds.size():
		var b := beds[me]
		var to := Basis(Vector3.UP, b.xf.basis.get_euler().y)
		_hat_at = Vector3(0.72 if (to.inverse() * (home - b.xf.origin)).x >= 0.0 else -0.72, 0.01 - b.size.y, -0.45)  # на полу у кровати
		return Transform3D(to, b.xf.origin + Vector3(0, b.size.y * 0.5, 0))
	# Кроватей не хватило: рядом с ними на полу, от стены в комнату; последний - поперёк, в ногах.
	_padded = true
	var b := beds[0].xf
	var turn := Basis(Vector3.UP, b.basis.get_euler().y)
	var side := signf((turn.inverse() * (home - b.origin)).x)
	if absf((turn.inverse() * (home - b.origin)).x) < 0.2:
		side = 1.0
	var at := Vector3(b.origin.x, b.origin.y - beds[0].size.y * 0.5, b.origin.z)
	if str(village.style) == "tent":
		# В чуме лежат рядком поперёк входа, ногами к нему: крайний ещё помещается под скатом, дальше уже наружу.
		var c := turn.inverse() * (b.origin - home)
		var x := maxf(absf(c.x) - 0.78 * me, -0.86) * (signf(c.x) if absf(c.x) > 0.1 else 1.0)
		return Transform3D(turn, Vector3(home.x, at.y, home.z) + turn * Vector3(x, 0, -0.02))
	if me >= 3:
		return Transform3D(turn * Basis(Vector3.UP, PI * 0.5), at + turn * Vector3(1.35 * side, 0, -1.72))
	return Transform3D(turn, at + turn * Vector3((1.02 * me + 0.04) * side, 0, 0.05))


var _padded := false
var _hat_at := Vector3.INF  # куда положить шляпу; INF - некуда, гамак


## Лечь на землю: по высоте самого высокого места под телом, чтобы не провалиться в кочку.
func _on_ground(p: Vector3, yaw: float) -> Transform3D:
	var d := Vector3(sin(yaw), 0, cos(yaw)) * 0.8
	var y := -1e9
	for k: float in [-1.0, 0.0, 1.0]:
		y = maxf(y, G.world.surface(p.x + d.x * k, p.z + d.z * k, p.y + 1.2))
	return Transform3D(Basis(Vector3.UP, yaw), Vector3(p.x, y, p.z))


func _lie_down() -> void:
	if lodging == null and brain == null and _roofed(home) and _late_t < 3 and G.flat(global_position - G.player.global_position).length() < 45.0:
		# Пока укладывался, постель заняли или она дальше шага: ещё подойдёт, а не ляжет посреди двора.
		_find_slot()
		if _bunk().origin.distance_to(global_position) > STRIDE and not newborn() and not Rim.leap(global_position, _bunk().origin):
			_late_t += 1
			state = "walk"
			_t = 0.0
			return
	_late_t = 0
	_lying = true
	collision_layer = 0
	velocity = Vector3.ZERO
	var t := _bunk()
	if lodging == null and brain == null:
		_find_slot()  # занято: ложится на свободное
		t = _bunk()
	if t.origin.distance_to(global_position) > STRIDE and not newborn() and not Rim.leap(global_position, t.origin):
		t = _on_ground(global_position, _yaw)  # до постели так и не дошёл, а на него смотрят: ложится, где стоит
	global_position = t.origin
	rotation.y = t.basis.get_euler().y
	_yaw = rotation.y
	_indoors = _roofed(t.origin + Vector3(0, 0.4, 0))
	_flat_out()
	if _padded:
		if _hat and _hat.visible or _sk._name == "man2_bare" or _sk._name.contains(":straw:") and _sk._name.ends_with("_bare"):
			_hat.position = Vector3(0.62, 0.02, -0.55)
			_hat.visible = true
		if _pad == null:
			_pad = G.model("f_bedroll", self)
			_pad.scale = Vector3.ONE / scale.x
		_pad.visible = true
		_sk.position.y += 0.13 / scale.x
	reset_physics_interpolation()


## Лёг: на спину, лицом вверх, головой к изголовью. Глаза закрыты, шляпа рядом.
func _flat_out() -> void:
	_reveal()
	_tool.mesh = null
	_blaze(false)
	_hop = 0.0
	_swim = 0.0
	_sk.rotation = Vector3(PI * 0.5, PI, 0)
	_sk.position = Vector3(0, 0.15, 1.6 - 0.74 / scale.x)  # голова на подушке, какого бы роста ни был
	_tool.mesh = null
	_load.visible = false
	for q: String in ["hips", "chest", "head", "armL", "armR", "legL", "legR"]:
		_pose(q, Vector3.ZERO, 1.0)
	# Каждый спит по-своему: руки на животе или вдоль тела, голова чуть набок.
	var o := 1.0 if seed_v % 2 else -1.0
	_pose("head", Vector3(0.05, 0.22 * o, 0.10 * o), 1.0)
	_pose("armL", Vector3(0.35, 0, 0.12) if seed_v % 3 else Vector3(0.05, 0, -0.10), 1.0)
	_pose("armR", Vector3(0.35, 0, -0.12) if seed_v % 3 else Vector3(0.05, 0, 0.10), 1.0)
	_pose("legL", Vector3(0, 0, -0.07), 1.0)
	_pose("legR", Vector3(0, 0, 0.07), 1.0)
	_sk.shift("hips", Vector3.ZERO, 1.0)
	_shut_eyes(true)
	var bare := _sk._name + "_bare"
	if _sk._name.begins_with("w:") or G._people.has(bare):
		_sk.become(bare)
		if _hat == null and (bare == "man2_bare" or bare.contains(":straw:")):
			_hat = G.model("hat", self)
			_hat.visible = false
		if _hat and _hat_at != Vector3.INF:
			_hat.position = _hat_at
			_hat.visible = true


## Веки: те же, что у открытых глаз, только опущены до низа.
func _shut_eyes(on: bool) -> void:
	if not on:
		if _lids:
			_lids.visible = false
		return
	if _lids == null:
		var at := BoneAttachment3D.new()
		_sk.add_child(at)
		at.bone_name = "head"
		_lids = MeshInstance3D.new()
		_lids.mesh = _lid_mesh()
		_lids.material_override = G.mat("person")
		var tan: Variant = G.dyed(_sk.mi, "skin")
		if tan != null:
			G.dye(_lids, "skin", tan)
		if kid:
			_lids.scale = Vector3.ONE * 1.34
		Shade.cast(_lids, false)
		at.add_child(_lids)
	_lids.visible = true


static var _lid: ArrayMesh
const LID := Vector3(0.0520, 0.0555, 0.0410)  # полуоси века, метров


## Два пухлых века с тёмной дугой ресниц. Место, поворот и размер глаз - из tools/art/human.py (там же рост модели, 1,1):
## веко выпуклее блика на зрачке, иначе глаза видны сквозь закрытые веки.
static func _lid_mesh() -> ArrayMesh:
	if _lid:
		return _lid
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	const U := 20
	const W := 14
	for s: float in [-1.0, 1.0]:
		var turn := Basis(Vector3.UP, -s * 0.15)
		var o := Vector3(0.0858 * s, 0.2761, -0.1956)
		var base := v.size()
		for j in W + 1:
			var b := lerpf(-PI * 0.5, PI * 0.5, float(j) / W)
			for i in U + 1:
				var a := i * TAU / U
				var d := Vector3(cos(b) * cos(a), sin(b), cos(b) * sin(a))
				v.append(o + turn * (d * LID))
				n.append((turn * (d / LID)).normalized())
				var lash := j >= 4 and j <= 5
				c.append(Color(0.22, 0.15, 0.13, 1.0) if lash else Color(0.92, 0.735, 0.59, 1.0))
				uv.append(Vector2(0.0 if lash else 8.0, 0.0))
		for j in W:
			for i in U:
				var k := base + j * (U + 1) + i
				idx.append_array([k, k + 1, k + U + 1, k + 1, k + U + 2, k + U + 1])
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_NORMAL] = n
	a[Mesh.ARRAY_COLOR] = c
	a[Mesh.ARRAY_TEX_UV] = uv
	a[Mesh.ARRAY_INDEX] = idx
	_lid = ArrayMesh.new()
	_lid.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return _lid


func _get_up() -> void:
	if not _lying:
		return
	_lying = false
	visible = true
	lodging = null
	rolled = false
	collision_layer = G.LAYER_BODY
	_sk.rotation = Vector3.ZERO
	_sk.position = Vector3.ZERO
	_shut_eyes(false)
	if _pad:
		_pad.visible = false
	if _hat:
		_hat.visible = false
	if _sk._name.ends_with("_bare"):
		_sk.become(_sk._name.trim_suffix("_bare"))
	if not Detour.hut_at(global_position, 0.12).is_empty():
		_duck = 1.0  # выпрямится уже снаружи
		_under = true
		_duck_t = 0.25
	global_position.y += 0.3
	reset_physics_interpolation()


func _go(p: Vector3) -> void:
	var yard := Route.plot(village)
	if not yard.is_empty() and p != home and Route.gap(yard, p) < 0.3:
		p = Route.outside(yard, p, 0.9)  # на стройку смотрят снаружи
	var hull := Detour.ship_at(p, 0.2)
	if not hull.is_empty():
		p = Detour.stand(hull, p, global_position)
	_goal = p
	_post = Vector3.INF
	state = "walk"
	_t = 26.0


var _post := Vector3.INF  # лицом к чему работает: грядка, наковальня, вода. INF - шёл не работать


func _arrive() -> void:
	var h := G.sky.hour()
	# Мотыгой, молотом и удочкой машут только там, где есть грядка, наковальня или вода. Раньше так «работал» всякий, кто
	# подошёл к своему месту, даже ребёнок у костра, - и бил воздух.
	var to := (_post - global_position) * Vector3(1, 0, 1) if _post != Vector3.INF else Vector3.INF
	state = "work" if _post != Vector3.INF and to.length() < 3.4 and h > 5.8 and h < 18.6 else "idle"
	_deed = ""
	if state == "work":
		_yaw = atan2(-to.x, -to.z)
	_t = G.rng.randf_range(7.0, 16.0)
	var late := h + float(seed_v % 10) * 0.08
	if (late > 22.0 or late < 5.8) and global_position.distance_to(home) > 2.5:
		_t = 1.0  # обошёл преграду - и дальше к постели, а не стоит посреди ночи


func hurt(dmg: float, _from: Vector3, who: Node3D) -> void:
	if kid:
		startle(_from, who)
		return
	if who is Person and (brain is War.Warrior or (who as Person).brain is War.Warrior):
		dmg = G.folk.war.soften(self, dmg)
		if dmg <= 0.0:
			return
	hp -= dmg
	G.snd.say(self, "hurt", 2.0)
	Fx.burst(global_position + Vector3(0, 1.2, 0), Color("a8332a"), 6, 1.6, 0.03)
	inbound = Vector3.INF
	if brain:
		brain.hurt(self, who)
	if who == G.player and not guest and not brain is Grudge.Bully:
		Feud.add(self, 1)  # сами полезли - обижаться не на что
	if who == G.player and brain == null:
		var how := G.folk.trial.blow(self, dmg)
		if hp > 0.0 and G.folk.trial.hush(village, "hit", 15, false, how):
			state = "idle"  # один удар без ран: окрикнули, и пока всё
			_t = 4.0
			return
		village.rep = int(village.rep) - 15
		G.folk.gossip.bad(village, "hit", 15, true, how)
		if G.folk.trial.now.is_empty():  # повели к старосте - самосуда не будет
			_angry = 14.0
			_rile(12.0)
		G.say(Lang.t("Жители это запомнят"), "bad")
	if hp <= 0.0:
		dead = true
		slain = who
		if who is Creature:
			G.folk.defend.mourn(self, who)
		if who == G.player and Kin.has(village, index):
			(village.get_or_add("taken", []) as Array).append([snappedf(G.sky.time, 0.01), woman, index])
		G.folk.graves.fresh = {}
		Kin.die(village, index, _killer(who))
		if who == G.player and not brain is Harbor.Hand:  # на судне свои счёты: там узнают, только если останутся свидетели
			village.rep = int(village.rep) - 30
			G.folk.gossip.bad(village, "kill", 40, true)
		_drop_steps()  # что нёс, то не пропадает вместе с ним
		G.folk.farewell.fall(self, G.folk.graves.fresh)
		G.folk.people.erase(self)
		queue_free()


## Отчего погиб: это потом напишут на кресте. Пометку fate ставит то, у чего нет хозяина, - упавшее дерево.
func _killer(who: Node3D) -> String:
	if who is Creature:
		return "beast:" + (who as Creature).kind
	if who == null:
		return str(get_meta("fate", ""))
	if who == G.player:
		return "player"
	if brain is War.Warrior:
		return "march" if (brain as War.Warrior).attack else "raid"
	return "raid" if who is Person and (who as Person).brain is War.Warrior else ""


func listen() -> void:
	if state == "sleep":
		_get_up()
		state = "idle"
		_t = 12.0
	_talk = 1.2


# --- движение тела


func _pose(b: String, r: Vector3, k: float) -> void:
	_sk.pose(b, r, k)


var _brand: MeshInstance3D = null


## Факел в руке горит: язык пламени и отсвет вокруг.
func _blaze(on: bool) -> void:
	if _brand == null:
		if not on:
			return
		_brand = G.model("flame_small", _tool, false)
		_brand.position = Vector3(0, _tool.mesh.get_aabb().end.y - 0.02, 0)
		Glow.make(_brand, Color(1.0, 0.74, 0.44), 8.0, 1.3)
	_brand.visible = on


var tip := 0.0  # ведро: 0 - висит ровно, 1 - опрокинуто


## Ведро висит на дужке отвесно, как бы ни махала рука, а выливая, его наклоняют от себя.
func _pail(on: bool) -> void:
	if on:
		_tool.top_level = true
		var b := Basis(Vector3.UP, _yaw) * Basis(Vector3.RIGHT, -2.0 * tip)
		_tool.global_transform = Transform3D(b * Basis.from_scale(scale), (_tool.get_parent() as Node3D).global_position - b.y * lerpf(0.33, 0.12, tip) * scale.y)
	elif _tool.top_level:
		_tool.top_level = false
		_tool.transform = Transform3D(Basis(Vector3.RIGHT, deg_to_rad(-80)), Vector3(0, -0.02, -0.06))


var _cord: MeshInstance3D = null


## Вязка держится за грудь, как и обе руки, и поднимается вместе с ними. Руки заняты другим или ещё не сошлись - её не видно.
func _bind(dist: float) -> void:
	if not tied:
		if _cord:
			_cord.get_parent().queue_free()
			_cord = null
		return
	if _cord == null:
		if dist > 30.0 or _sk._name.begins_with("w:") and not Dress.soon(_sk._name):
			return  # толщину рук меряют по подробному телу: ещё складывается - подождёт
		var at := BoneAttachment3D.new()
		_sk.add_child(at)
		at.bone_name = "chest"
		_cord = Cords.node(Cords.theirs(_sk), at)
	var r := _sk.turned("armR").get_euler()
	var l := _sk.turned("armL").get_euler()
	_cord.visible = dist < 30.0 and absf(r.z + Cords.FOLD) < 0.05 and absf(l.z - Cords.FOLD) < 0.05 and absf(r.x - l.x) < 0.05 and absf(r.y) + absf(l.y) < 0.05
	_cord.transform = Transform3D(Basis(Vector3.RIGHT, r.x), Vector3(0, Cords.SHOULDER.y * Cords.BIG, 0) - _sk.joint("chest"))


## Где верёвка на связанных руках, в мире.
func wrists() -> Vector3:
	return _cord.global_transform * Cords.hold() if _cord else global_transform * Vector3(0, 0.88, -0.36)


var _covered := false  # закрыт от глаз стеной или холмом, см. Creature._look_out
var _cover_t := 0.0


## Закрыт ли от глаз: голова, грудь, колени и плечи. Спрашиваем несколько раз в секунду, закрытого - чаще. Тело такого не рисуем, а костям
## спешить некуда: в городке за домами половина людей.
func _look_out(dt: float, dist: float) -> void:
	_cover_t -= dt
	if _cover_t > 0.0:
		return
	_cover_t = 0.12 if _covered else 0.4
	var now := false
	if dist > 15.0 and boarding == null and _deck_of == null and not _placed and not _lying:
		var p := global_position
		var side := Vector3(cos(_yaw), 0, -sin(_yaw)) * 0.45 * scale.y
		var fwd := Vector3(-sin(_yaw), 0, -cos(_yaw)) * 0.5
		var h := scale.y
		var pts: Array[Vector3] = [p + Vector3(0, 1.75 * h, 0), p + Vector3(0, 1.0 * h, 0), p + Vector3(0, 0.35 * h, 0), p + side + fwd + Vector3(0, 1.3 * h, 0), p - side + fwd + Vector3(0, 1.3 * h, 0)]
		now = Veil.hidden(G.player.camera.global_position, Veil.drift(0.25), pts)
	_hide(now)


## Дальше его некому проверять (лёг, ушёл на недостроенную землю): за стеной его больше не прячем.
func _reveal() -> void:
	if _covered:
		_hide(false)
		_sk.near(global_position.distance_to(G.player.global_position), 11.0)


func _hide(on: bool) -> void:
	_covered = on
	_sk.shut = on


func _animate(_dt: float, sp: float, dist: float) -> void:
	# Кого ведут по палубе, тот живёт каждый шаг физики, а рисуют его раз в кадр: руки и ноги чаще не нужны.
	_gait = sp
	var every := 3 if _covered else 2 if dist > 30.0 else 1  # издали руки и ноги - через кадр; закрытого стеной выдаёт только тень
	if _calm > 0.6 and dist > 4.0 and _rests(sp):
		every = maxi(every, 2 if dist < 8.0 else 3)  # дыхание и поворот головы за три кадра - доли точки экрана
	if Engine.get_process_frames() - _posed < every or dist > 12.0 and not snap and Engine.get_physics_frames() - _posed_step < 2:
		return  # дальше 12 м руки и ноги - 30 раз в секунду: через шаг физики, а на медленной машине и так каждый кадр
	_posed = Engine.get_process_frames()
	var c := Laps.open()
	_act(sp, dist)
	Laps.shut(&"шаг людей: поза", c)


var _calm := 0.0  # с: столько стоит или сидит в одной и той же позе
var _calm_as := ""


## Стоит или сидит и ничего руками не делает.
func _rests(sp: float) -> bool:
	return sp < 0.05 and state == _calm_as and state in ["idle", "sit"] and _wave <= 0.0 and _dine <= 0.0 and _swim <= 0.0 and _angry <= 0.0 and _talk <= 0.0 and not tied and not snap and (_duck <= 0.0 or _duck >= 1.0) and (brain == null or brain.task == "")


const LEG := 0.65


## Шаг и стойка со свободными руками или с ношей: те же числа, что и дальше в _act, только посчитаны в ядре.
func _stride(dt: float, sp: float, dist: float) -> void:
	var tm := Time.get_ticks_msec() * 0.001 + float(seed_v % 50)
	var look := sin(tm * 0.37) * 0.4
	if dist < 7.0:
		var to := G.player.global_position - global_position
		look = clampf(angle_difference(_yaw, atan2(-to.x, -to.z)), -1.1, 1.1)
		if brain is Mate and (brain as Mate).s.breaker.guilty():
			look = 0.75 if look <= 0.0 else -0.75  # виноват: прячет глаза
	_walk = _sk.stroll(dt, sp, _walk, snap, LEG, SOLE, look, tm, 0 if not _load.visible else 2 if _load.transform.origin.y > 1.2 else 1)
	snap = false
	if sp > 0.3 and dist < 14.0 and (sin(_walk) > 0.0) != _odd:
		_odd = not _odd
		G.snd.step(global_position, lerpf(-21.0, -16.0, clampf((sp - 2.2) / 2.2, 0.0, 1.0)))


## Руки ничем особым не заняты: поза идущего и стоящего, её считает ядро одним вызовом.
func _strolls(sp: float) -> bool:
	return not (state == "work" and sp < 0.2) and not bearing and not tray and not tied and poles == 0 and _wave <= 0.0 and not (brain and brain.task == "shove" and sp > 0.05)


func _act(sp: float, dist: float) -> void:
	var tick := get_physics_process_delta_time()
	var dt := clampf((Engine.get_physics_frames() - _posed_step) * tick, tick, 0.25)
	_calm = _calm + dt if _rests(sp) else 0.0
	_calm_as = state
	_posed_step = Engine.get_physics_frames()
	var out := Creature.unseen(self)
	if not out:
		var c := Laps.open()
		_look_out(dt, dist)
		Laps.shut(&"шаг людей: поза: взгляд сквозь стены", c)
	_sk.near(dist, 11.0)
	if tied or _cord:
		_bind(dist)
	if dist > 60.0 or out or _covered and dist > Shade.REACH + 5.0:
		return
	var hews := _afloat and brain != null and brain.task == "hew" and sp < 0.2  # рубит борт, держась на воде
	var w := _want_tool() if _swim < 0.3 or hews else ""
	if w != "" or _tool.mesh != null:
		var held: Mesh = null if w == "" else G.mesh(Items.get_def(w).get("m", w))
		if held != _tool.mesh:
			_tool.mesh = held
	_pail(w.begins_with("bucket"))
	_blaze(w == "torch")
	_work += dt
	var stooped := false
	if _swim <= 0.0 and _dish == null and not hews and state in ["walk", "idle"] and _strolls(sp):
		# Идёт или просто стоит, руки свободны или с ношей: так живут почти все, и весь счёт шага ведёт ядро.
		_dine = 0.0
		_stoop(dt)
		stooped = true
		if _duck <= 0.02 and not (_under and state == "idle" and sp < 0.2):
			_stride(dt, sp, dist)
			return
	var a := clampf(sp / 0.9, 0.0, 1.0)
	var run := clampf((sp - 2.2) / 2.2, 0.0, 1.0)
	var k := 1.0 if snap else 1.0 - exp(-dt * 14.0)
	snap = false
	var tm := Time.get_ticks_msec() * 0.001 + float(seed_v % 50)
	var leg := LEG
	var swing := lerpf(0.55, 0.95, run) * lerpf(0.6, 1.0, a)
	_walk = fmod(_walk + Limbs.turn(sp * dt, leg, swing), TAU)
	var s := sin(_walk)
	if sp > 0.3 and dist < 14.0 and (s > 0.0) != _odd:
		_odd = s > 0.0
		G.snd.step(global_position, lerpf(-21.0, -16.0, run))
	var look := sin(tm * 0.37) * 0.4
	if dist < 7.0:
		var to := G.player.global_position - global_position
		look = clampf(angle_difference(_yaw, atan2(-to.x, -to.z)), -1.1, 1.1)
		if brain is Mate and (brain as Mate).s.breaker.guilty():
			look = 0.75 if look <= 0.0 else -0.75  # виноват: прячет глаза
	if hews:
		_hew_afloat(k, tm)
		return
	if _swim > 0.0:
		_crawl(dt, sp, dist)
		if _swim > 0.35:
			_bowl(false)
			return
	_dine = maxf(0.0, _dine - dt) if state == "sit" else 0.0
	_bowl(_dine > 0.0 and dist < 30.0)
	if not stooped:
		_stoop(dt)
	if (state == "sit" or _under and state == "idle") and sp < 0.2:
		# Сидит у огня: ноги вперёд, руки на коленях.
		_sk.shift("hips", Vector3(0, -0.53, 0), k)
		_pose("hips", Vector3.ZERO, k)
		_pose("chest", Vector3(sin(tm * 1.1) * 0.015, 0, sin(tm * 0.5) * 0.02), k)
		for q: String in ["L", "R"]:
			var o := 1.0 if q == "R" else -1.0
			_pose("leg" + q, Vector3(1.50, -0.18 * o, 0), k)
			if brain and brain.task == "row":
				# Все гребут в один такт: наклон вперёд, потянули на себя.
				var f := cos(Rowing.phase())
				_pose("arm" + q, Vector3(1.25 - 0.35 * f, 0, 0.12 * o), 1.0)
				_pose("chest", Vector3(0.22 * f, 0, 0), 1.0)
				continue
			if brain and brain.task == "nail":
				# На качелях у борта: левой держит доску, правой бьёт.
				var hit := smoothstep(0.0, 0.55, fmod(tm, 0.75) / 0.75)
				_pose("arm" + q, Vector3(2.05 - 0.75 * hit * hit, 0, -0.10) if q == "R" else Vector3(1.55, 0, 0.12), 1.0)
				continue
			if _dine > 0.0:
				var up := smoothstep(0.35, 0.95, sin(tm * 1.9))
				_pose("arm" + q, Vector3(1.20 + (0.85 * up if q == "R" else 0.0), 0, -0.22 * o - (0.12 * up if q == "R" else 0.0)), k)
				continue
			_pose("arm" + q, Vector3(1.30 if woman else 0.95, 0, -Cords.FOLD * o) if tied else Vector3(0.85, 0, 0.05 * o), 1.0 if tied else k)  # над юбкой на коленях руки выше
		if _dine > 0.0:
			# Наклоняется к куску, потом жуёт.
			var bite := smoothstep(0.35, 0.95, sin(tm * 1.9))
			_pose("head", Vector3(-0.10 - 0.14 * bite + sin(tm * 8.5) * 0.03 * (1.0 - bite), look * 0.35 * (1.0 - bite), 0), k)
			return
		_pose("head", Vector3(-0.10 + sin(tm * 0.6) * 0.06, look * 0.8, 0), 1.0 - exp(-dt * 4.0))
		if tied:
			_bind(dist)
		return
	if _duck > 0.02 and _swim <= 0.0 and state != "work":
		# Согнулся под скатом: ноги в коленях не гнутся, поэтому идёт на полуприседе, руками касаясь земли.
		_sk.shift("hips", Vector3(0, -0.40 * _duck, 0), k)
		_pose("hips", Vector3(-0.25 * _duck, 0, 0), k)
		_pose("legL", Vector3(0.85 * _duck + s * 0.30 * a, 0, 0), k)
		_pose("legR", Vector3(-0.55 * _duck - s * 0.30 * a, 0, 0), k)
		_pose("chest", Vector3(-0.80 * _duck, 0, 0), k)
		_pose("armL", Vector3(1.35 * _duck - s * 0.25 * a, 0, 0.08), k)
		_pose("armR", Vector3(1.35 * _duck + s * 0.25 * a, 0, -0.08), k)
		_pose("head", Vector3(0.55 * _duck, 0, 0), k)
		return
	if state == "work" and sp < 0.2 and (_on and not _steps.is_empty() and _steps[0].do in ["rake", "wrap"] or brain and brain.task == "stuff" and _steps.is_empty()):
		# Присел у кострища и выгребает золу обеими руками.
		var pull := sin(tm * 3.4)
		_sk.shift("hips", Vector3(0, -0.36, 0), k)
		_pose("hips", Vector3(-0.18, 0, 0), k)
		_pose("legL", Vector3(1.25, -0.12, 0), k)
		_pose("legR", Vector3(-0.55, 0, 0), k)
		_pose("chest", Vector3(-0.62 - 0.10 * pull, 0, 0), k)
		_pose("armL", Vector3(1.15 + 0.28 * pull, 0, 0.10), k)
		_pose("armR", Vector3(1.15 + 0.28 * pull, 0, -0.10), k)
		_pose("head", Vector3(0.20, 0, 0), k)
		return
	if state == "work" and sp < 0.2 and brain and brain.task == "climb" and _steps.is_empty():
		# По приставному трапу: рука и нога накрест, ноша или ведро - в правой.
		var r := sin(tm * 6.2)
		var full := _load.visible or w.begins_with("bucket")
		_sk.shift("hips", Vector3(0, 0.03 * absf(r), 0), k)
		_pose("hips", Vector3(-0.08, 0.10 * r, 0), k)
		_pose("legL", Vector3(0.45 + 0.42 * r, 0, 0), k)
		_pose("legR", Vector3(0.45 - 0.42 * r, 0, 0), k)
		_pose("chest", Vector3(-0.05, 0.08 * r, 0), k)
		_pose("armL", Vector3(2.15 - 0.40 * r, 0, 0.05), k)
		_pose("armR", Vector3(2.30, 0, 0.10) if _load.visible else Vector3(0.10, 0, 0.32) if full else Vector3(2.15 + 0.40 * r, 0, -0.05), k)
		_pose("head", Vector3(0.18, 0, 0), k)
		return
	# Ноги и руки - цельные бруски: качаются от бедра и плеча крест-накрест, тело подпрыгивает в такт.
	if _strolls(sp):
		_sk.walk(k, 1.0 - exp(-dt * 5.0), s, swing, a, run, leg, SOLE, look, tm, 0 if not _load.visible else 2 if _load.transform.origin.y > 1.2 else 1)
		return
	_sk.shift("hips", Vector3(0, -leg * (1.0 - cos(s * swing)) * a - SOLE, 0), k)
	_pose("hips", Vector3(-run * 0.08, -s * 0.06 * a, 0), k)
	for q: String in ["L", "R"]:
		_pose("leg" + q, Vector3(s * swing * a * (-1.0 if q == "R" else 1.0), 0, 0), k)
	if state == "work" and sp < 0.2:
		_labour(dt, k, dist)
		return
	_pose("chest", Vector3(0, s * 0.09 * a, 0), k)
	if bearing:
		_pose("armL", Vector3(2.75, 0, 0.14), k)
		_pose("armR", Vector3(2.75, 0, -0.14), k)
		_pose("head", Vector3(-0.05, 0, 0), k)
		return
	if brain and brain.task == "shove" and sp > 0.05:
		# Налёг на борт и идёт вместе с лодкой.
		_pose("chest", Vector3(-0.55, s * 0.05 * a, 0), k)
		_pose("armL", Vector3(1.75, 0, 0.12), k)
		_pose("armR", Vector3(1.75, 0, -0.12), k)
		_pose("head", Vector3(0.35, 0, 0), k)
		return
	if poles != 0:
		# Носилки: передний держит жерди за спиной, задний перед собой.
		_pose("armL", Vector3(-0.42 if poles > 0 else 0.60, 0, -0.02), k)
		_pose("armR", Vector3(-0.42 if poles > 0 else 0.60, 0, 0.02), k)
		_pose("head", Vector3(-0.16, look * 0.2, 0), 1.0 - exp(-dt * 5.0))
		return
	if tray:
		_pose("armL", Vector3(1.05, 0, 0.10), k)
		_pose("armR", Vector3(1.05, 0, -0.10), k)
		_pose("head", Vector3(-0.12, look * 0.3, 0), 1.0 - exp(-dt * 5.0))
		return
	if tied:
		# Руки перед собой, запястья вместе, голова опущена.
		_pose("armL", Vector3(0.62, 0, Cords.FOLD), 1.0)  # связаны: не разводятся и на миг, иначе верёвка на них не лежит
		_pose("armR", Vector3(0.62, 0, -Cords.FOLD), 1.0)
		_bind(dist)
		_pose("head", Vector3(-0.30, look * 0.4, 0), 1.0 - exp(-dt * 5.0))
		return
	var calm := sin(tm * 1.7)
	for q: String in ["L", "R"]:
		var o := 1.0 if q == "R" else -1.0
		if q == "R" and _wave > 0.0:
			_pose("armR", Vector3(0.15, 0, 2.60 + sin(tm * 10.0) * 0.28), k)
			continue
		if _load.visible:
			# Бревно держит на плече, камень - перед собой.
			var long := _load.transform.origin.y > 1.2
			_pose("arm" + q, Vector3(2.35 if long and q == "R" else 0.5 if long else 1.15, 0, 0.10 * o), k)
			continue
		_pose("arm" + q, Vector3(s * o * swing * 0.95 * a + calm * 0.03, 0, (0.05 + calm * 0.025 + 0.06 * run) * o), k)
	_pose("head", Vector3(sin(tm * 0.7) * 0.05 + run * 0.06, look - s * 0.06 * a, sin(tm * 0.43) * 0.03), 1.0 - exp(-dt * 5.0))


## На плаву стоймя: ногами держится на воде, левой за борт, правой бьёт топором. Удар в такт _work: 0 - топор только что вошёл.
func _hew_afloat(k: float, tm: float) -> void:
	_swim = maxf(0.0, _swim - 0.05)
	var up := smoothstep(0.25, 0.95, _work)
	_sk.shift("hips", Vector3.ZERO, k)
	_pose("hips", Vector3(0.05, 0, 0), k)
	_pose("chest", Vector3(-0.10 + 0.16 * up, 0.22 * up, 0), k)
	_pose("head", Vector3(-0.08, 0, 0), k)
	_pose("armL", Vector3(1.45, 0, 0.10), k)
	_pose("armR", Vector3(1.15 + 1.35 * up, 0, -0.08), 1.0 - pow(1.0 - k, 2.0))
	for q: String in ["L", "R"]:
		_pose("leg" + q, Vector3(0.12 + sin(tm * 4.2 + (PI if q == "R" else 0.0)) * 0.34, 0, 0), k)


var _deed := ""  # чем занят без поручения: cook - стряпает у своей печи


## Каким движением сейчас работает. Пусто - своим ремеслом: мотыга, молот, удочка. Бить не по чему - стоит, а не машет.
func toil() -> String:
	if not alarm.is_empty():
		return str(alarm.task)
	var what: String = brain.task if brain and _steps.is_empty() else str(_steps[0].do) if not _steps.is_empty() else _deed
	return "wait" if state == "work" and Toil.vain(self, what) else what


var _blank := false  # перед ним пусто, см. Toil.vain
var _blank_t := 0


## Работа: замах медленный, удар быстрый, отдача короткая. У каждого ремесла свой ход.
func _labour(_dt: float, k: float, dist: float) -> void:
	var tm := Time.get_ticks_msec() * 0.001
	var what := toil()
	if what == "aim":
		# Лук или ружьё наготове: левая рука вперёд, правая у щеки.
		_pose("chest", Vector3(0, -0.45, 0), k)
		_pose("armL", Vector3(1.50, 0.10, 0.30), k)
		_pose("armR", Vector3(1.45, 0.0, -0.55), k)
		_pose("head", Vector3(0, 0.35, 0), k)
		return
	if what == "helm":
		var turn := sin(tm * 0.6) * 0.18
		_pose("chest", Vector3(-0.08, 0, 0), k)
		_pose("armR", Vector3(1.20 + turn, 0, -0.18), k)
		_pose("armL", Vector3(1.20 - turn, 0, 0.18), k)
		_pose("head", Vector3(0.02, sin(tm * 0.3) * 0.4, 0), k)
		return
	if what in ["pole", "tie"]:
		# Шест: упёрся и навалился, перехватил. Верёвка: согнулся над жердью, руки ходят врозь.
		var f := Rowing.phase() * 0.62
		var pole := what == "pole"
		var push := sin(f) if pole else sin(tm * 4.2)
		_pose("chest", Vector3(-0.12 - 0.20 * maxf(0.0, push), 0, 0) if pole else Vector3(-0.80, push * 0.08, 0), k)
		_pose("armR", Vector3(1.45 - 0.35 * push, 0, -0.10) if pole else Vector3(1.20 + 0.25 * push, 0, 0.10 + 0.12 * push), k)
		_pose("armL", Vector3(1.05 - 0.35 * push, 0, -0.28) if pole else Vector3(1.20 - 0.25 * push, 0, -0.10 + 0.12 * push), k)
		_pose("head", Vector3(-0.05 if pole else 0.20, 0, 0), k)
		return
	if what == "wait":
		_pose("chest", Vector3(0, sin(tm * 0.5) * 0.10, 0), k)
		_pose("armR", Vector3(0.10, 0, 0.06), k)
		_pose("armL", Vector3(0.10, 0, -0.06), k)
		_pose("head", Vector3(0.02, sin(tm * 0.4) * 0.35, 0), k)
		return
	if what == "haul":
		# Тянут канат: руки вперёд, тело откидывается назад рывком.
		var f := maxf(0.0, sin(Time.get_ticks_msec() * 0.003))
		_pose("chest", Vector3(-0.10 - 0.28 * f, 0, 0), k)
		_pose("armL", Vector3(1.35 - 0.3 * f, 0, 0.10), k)
		_pose("armR", Vector3(1.50 - 0.3 * f, 0, -0.10), k)
		return
	if what == "shove":
		var f := maxf(0.0, sin(tm * 3.0))
		_pose("chest", Vector3(-0.45 - 0.15 * f, 0, 0), k)
		_pose("armL", Vector3(1.70, 0, 0.12), k)
		_pose("armR", Vector3(1.70, 0, -0.12), k)
		_pose("head", Vector3(0.30, 0, 0), k)
		return
	if what == "bail":
		var mv := sin(tm * 2.6)
		_pose("chest", Vector3(-0.30 - mv * 0.25, 0, 0), k)
		_pose("armR", Vector3(0.95 - mv * 0.55, 0, 0.0), k)
		_pose("armL", Vector3(0.95 - mv * 0.55, 0, 0.1), k)
		_pose("head", Vector3(-0.1, 0, 0), k)
		return
	if what == "wring":
		# Выжимает тряпку: кулаки у груди крутятся навстречу.
		var tw := sin(tm * 4.2) * 0.35
		_pose("chest", Vector3(-0.22, 0, 0), k)
		_pose("armR", Vector3(1.25 + tw, 0, -0.42), k)
		_pose("armL", Vector3(1.25 - tw, 0, 0.42), k)
		_pose("head", Vector3(-0.2, 0, 0), k)
		return
	if what == "sew":
		# Шьёт мешок: левая держит ткань, правая тянет нитку.
		var pull := smoothstep(-0.2, 0.9, sin(tm * 3.1))
		_pose("chest", Vector3(-0.20, 0, 0), k)
		_pose("armL", Vector3(1.05, 0, 0.30), k)
		_pose("armR", Vector3(1.05 + 0.55 * pull, 0, -0.35 + 0.45 * pull), k)
		_pose("head", Vector3(-0.25, 0, 0), k)
		return
	if what == "pour":
		# Поднял ведро над планширем, вынес за борт и опрокинул.
		_pose("chest", Vector3(-0.10 - 0.16 * tip, 0, 0), k)
		_pose("armR", Vector3(1.95 - 0.10 * tip, 0, -0.16), k)
		_pose("armL", Vector3(1.85 - 0.10 * tip, 0, 0.34), k)
		_pose("head", Vector3(-0.18, 0, 0), k)
		return
	if what == "quench":
		# Замах ведром и плеск под ноги огню.
		var u := smoothstep(0.35, 0.75, fmod(_work, 1.3) / 1.3)
		_pose("chest", Vector3(0.10 - 0.42 * u, 0, 0), k)
		_pose("armR", Vector3(1.75 - 0.75 * u, 0, -0.12), k)
		_pose("armL", Vector3(1.60 - 0.70 * u, 0, 0.12), k)
		_pose("head", Vector3(-0.15 - 0.15 * u, 0, 0), k)
		return
	if what == "eat":
		# Подносит ко рту, откусывает, жуёт.
		var up := smoothstep(-0.2, 0.7, sin(tm * 2.1))
		_pose("chest", Vector3(-0.06, 0, 0), k)
		_pose("armR", Vector3(1.15 + 0.95 * up, 0, -0.30 - 0.12 * up), k)
		_pose("armL", Vector3(0.35, 0, 0.06), k)
		_pose("head", Vector3(-0.16 * up + sin(tm * 9.0) * 0.035 * (1.0 - up), 0, 0), k)
		return
	if what == "cut" and not _steps.is_empty() and (_steps[0].has("flesh") or _steps[0].has("track")):
		# Режет ножом: нагнулся, левой придерживает, правая водит на себя и от себя.
		var mv := sin(tm * 4.6)
		_pose("chest", Vector3(-0.28 if _steps[0].has("hung") else -0.72, 0.06 * mv, 0), k)
		_pose("armR", Vector3(1.20 + 0.30 * mv, 0, -0.10), k)
		_pose("armL", Vector3(1.25, 0, 0.12), k)
		_pose("head", Vector3(0.05, 0, 0), k)
		return
	if what == "cook":
		_pose("chest", Vector3(-0.18, 0, 0), k)
		_pose("armR", Vector3(1.05, sin(tm * 3.0) * 0.25, sin(tm * 3.0 + 1.5) * 0.15), k)
		_pose("armL", Vector3(0.75, 0, 0.2), k)
		_pose("head", Vector3(-0.25, 0, 0), k)
		return
	if what in ["stab", "hew"]:
		var u := clampf(_work / 0.75, 0.0, 1.0)
		var go := smoothstep(0.0, 0.25, u) * (1.0 - smoothstep(0.35, 1.0, u))
		_pose("chest", Vector3(-0.10 - go * 0.25, 0.25 - go * 0.55, 0), k)
		_pose("armR", Vector3(1.05 + go * 0.45, 0, 0.02) if what == "stab" else Vector3(2.5 - go * 1.7, 0, 0.05), k)
		_pose("armL", Vector3(0.95, 0, 0.35), k)
		_pose("head", Vector3(-0.05, 0, 0), k)
		return
	if what in ["lift", "drop"]:
		# Нагибается к земле и поднимает.
		_pose("chest", Vector3(-0.85, 0, 0), k)
		_pose("armR", Vector3(1.25, 0, 0.05), k)
		_pose("armL", Vector3(1.25, 0, -0.05), k)
		_pose("head", Vector3(0.25, 0, 0), k)
		return
	if bearing:
		# Подают наверх: руки вытянуты, взгляд на ношу.
		_pose("chest", Vector3(0.10, 0, 0), k)
		_pose("armR", Vector3(2.55 + sin(tm * 3.0) * 0.10, 0, -0.10), k)
		_pose("armL", Vector3(2.55 + sin(tm * 3.0 + 0.8) * 0.10, 0, 0.10), k)
		_pose("head", Vector3(0.45, 0, 0), k)
		return
	if what == "paint":
		# Кисть ходит вверх-вниз по доске.
		var mv := sin(tm * 4.2)
		_pose("chest", Vector3(-0.10, mv * 0.08, 0), k)
		_pose("armR", Vector3(1.35 + mv * 0.55, 0, 0.05), k)
		_pose("armL", Vector3(0.55, 0, 0.15), k)
		_pose("head", Vector3(0.05 + mv * 0.15, 0, 0), k)
		return
	if what == "saw":
		var mv := sin(tm * 7.0)
		_pose("chest", Vector3(-0.35, mv * 0.10, 0), k)
		_pose("armR", Vector3(0.95 + mv * 0.40, 0, 0.0), k)
		_pose("armL", Vector3(0.85, 0, 0.25), k)
		_pose("head", Vector3(-0.15, 0, 0), k)
		if dist < 26.0 and mv > 0.97 and G.rng.randf() < 0.3:
			G.snd.at("saw", global_position, -10.0)
		return
	if role in ["fisher", "weaver", "trader"]:
		var sway := sin(tm * 1.9) * (0.05 if role == "fisher" else 0.25)
		_pose("chest", Vector3(-0.05, 0, 0), k)
		_pose("armR", Vector3(1.15 + sway, 0, -0.06), k)
		_pose("armL", Vector3(1.15 - (0.0 if role == "fisher" else sway), 0, 0.06), k)
		_pose("head", Vector3(-0.22, sin(tm * 0.6) * 0.15, 0), k)
		return
	var period := 1.5 if role == "farmer" and brain == null else 1.15
	var was := _work - _dt
	var u := fmod(_work, period) / period
	var up := smoothstep(0.0, 0.52, u) * (1.0 - smoothstep(0.56, 0.68, u))
	var hit := smoothstep(0.60, 0.68, u) * (1.0 - smoothstep(0.72, 1.0, u))
	_pose("chest", Vector3(-0.10 + up * 0.20 - hit * 0.18, up * -0.20 + hit * 0.14, 0), k)
	_pose("armR", Vector3(1.0 + up * 1.55 - hit * 0.25, 0, 0.04), k)
	_pose("armL", Vector3(1.0 + (up * 1.45 - hit * 0.2 if role == "farmer" else 0.0), 0, 0.16), k)
	_pose("head", Vector3(-0.24 + up * 0.22, 0, 0), k)
	if fmod(was, period) / period < 0.64 and u >= 0.64 and dist < 26.0:
		G.snd.at({"chop": "chop", "cut": "chop", "dig": "pick", "build": "nail"}.get(what, {"farmer": "dig", "builder": "nail", "smith": "anvil", "hunter": "chop"}.get(role, "step_grass")), global_position, -9.0)
