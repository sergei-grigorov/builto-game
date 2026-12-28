class_name Cellmate
extends RefCounted
## Сосед по камере: капитан, которого заперли вместе с игроком. Сидит рядом и говорит, что думает: злится, если до бунта довёл
## игрок, винится, если сам. Бежит следом, помогает с засовом и талями, гребёт. У земли прощается: обиженный разнесёт это дома и
## больше не наймётся, а виноватый уходит без обиды и в долгу.

const CHAT := Vector2(65.0, 140.0)  # секунд между словами
const FAREWELL := 6.0  # столько постоят на берегу, прежде чем разойтись

var m: Dictionary  # {village, index, name, ...}
var blame := "me"  # чья вина: me - игрока, own - его самого
var _next := 18.0
var _ashore := 0.0
var _own := Squad.new()


static func make(rec: Dictionary, whose: String) -> Cellmate:
	var o := Cellmate.new()
	o.m = rec
	o.blame = whose
	o.m.merge({"role": "helm", "trade": "", "job": "own", "work": "trader", "fed": G.sky.time, "use": G.sky.time, "tired": 0.0, "since": G.sky.time, "near": G.sky.time, "at": G.arr(G.player.global_position), "post": G.arr(G.player.global_position)})
	o.m.erase("held")
	o._own.sea = true
	o._own.host = o
	o._own.mates = [o.m]
	o.person()
	return o


## Сам человек: прежний, если он рядом, иначе появляется возле игрока.
func person() -> Person:
	var was: Person = null
	for q in G.folk.people:
		if is_instance_valid(q) and not q.is_queued_for_deletion() and q.pname == m.name and q.brain is Mate and str((q.brain as Mate).m.get("village", "")) == str(m.village):
			was = q
			break
	if was and was.brain is Buddy:
		return was
	var b := Buddy.new()
	b.m = m
	b.s = _own
	b.of = self
	if was:
		b.ship = (was.brain as Mate).ship
		b.post = (was.brain as Mate).post
		was._drop_steps()
		was.tied = false
		was.brain = b
		return was
	var q := Brain.spawn(G.folk.villages.get(m.village, G.folk.around(G.player.global_position, 1)[0]), int(m.index), "trader", G.player.global_position + Vector3(0.8, 0, 0.5), b)
	q.pname = m.name
	return q


# --- слова


func tick(dt: float) -> void:
	var q := person()
	if q == null:
		return
	m.at = G.arr(q.global_position)
	var c := G.folk.culprit
	_next -= dt
	if _next <= 0.0 and G.player.rest != "lie" and q.global_position.distance_to(G.player.global_position) < 5.0 and G.hud.screen == null:
		_next = G.rng.randf_range(CHAT.x, CHAT.y)
		_chat(q, not c.me.is_empty() and c.me.held.step == "in")
	if not c.me.is_empty() or Breakaway.on():
		_ashore = 0.0
		return
	# На воле: до берега вместе, а там - каждый своей дорогой.
	var p := G.player
	if p.deck == null and p.vehicle == null and not p.in_water and Seaway.depth(p.global_position) < 0.2 and q.global_position.distance_to(p.global_position) < 12.0:
		_ashore += dt
	if _ashore > FAREWELL:
		bye(q)


func _chat(q: Person, locked: bool) -> void:
	var sour: Array[String] = [Lang.t("%s: доигрался, командир? И я с тобой заодно"), Lang.t("%s: я им говорил потерпеть. А ты всё подливал"), Lang.t("%s: сколько лет хожу, а в собственном трюме впервые сижу"), Lang.t("%s: молчи лучше. От твоих слов мы здесь и оказались")]
	var sorry: Array[String] = [Lang.t("%s: моя вина. Не углядел я за людьми"), Lang.t("%s: прости, командир. Пожадничал я, а сидим оба"), Lang.t("%s: выберемся - в долгу не останусь"), Lang.t("%s: надо было слушать, что в кубрике говорят. А я не слушал")]
	var free: Array[String] = [Lang.t("%s: греби, не оглядывайся"), Lang.t("%s: до земли вместе, а там видно будет"), Lang.t("%s: тихо ты. Голос над водой далеко слышно")]
	var list := free if not locked else sour if blame == "me" else sorry
	G.say(list[G.rng.randi() % list.size()] % q.pname)
	G.snd.say(q, "talk")


## Прощается у земли или в порту.
func bye(q: Person) -> void:
	var home: Dictionary = G.folk.villages.get(m.village, {})
	if blame == "me":
		G.say(Lang.t("%s: довёл людей ты, а сидел и я. Больше ты меня не наймёшь, и дома я всё расскажу") % m.name, "bad")
		G.folk.exodus.foes["%s:%d" % [m.village, int(m.index)]] = true  # больше не наймётся, см. Squad.can_hire
		if not home.is_empty():
			home.rep = int(home.rep) - 10
			G.folk.gossip._note(home, "left", 10, true)
	else:
		G.say(Lang.t("%s: ну, прощай, командир. Вина моя, и я её помню. Свидимся - отплачу") % m.name, "ok")
		if not home.is_empty():
			home.bond = minf(4.0, float(home.get("bond", 0.0)) + 1.0)
			G.folk.thanks(home, 4.0, "work")
	leave(q)


func leave(q: Person) -> void:
	var at := q.global_position if q else G.player.global_position
	if q:
		q.depart()  # уходит ногами, а встретится снова - тот же человек
	_own.host = null
	G.folk.culprit.pal = null
	var keep := {}
	for k: String in ["village", "index", "name", "work"]:
		keep[k] = m[k]
	keep.merge({"trade": "", "role": "", "job": "own", "fed": G.sky.time, "use": G.sky.time, "tired": 0.0, "at": G.arr(at), "post": G.arr(at), "since": G.sky.time, "near": G.sky.time})
	G.folk.exodus.depart([keep], at, "free", [str(m.village)]).t = 0.0


# --- для Mate: чей это человек


func label(q: Person, _m: Dictionary) -> String:
	return "%s, %s" % [q.pname, Lang.t("капитан, заперт с тобой") if not G.folk.culprit.me.is_empty() else Lang.t("идёт с тобой до земли")]


func options(_a: Acts, _q: Person, _m: Dictionary) -> bool:
	return true


func hurt(_q: Person, _m: Dictionary) -> void:
	blame = "me"


func save() -> Dictionary:
	return {"m": m.duplicate(true), "blame": blame}


## Держится возле игрока: в камере, на палубе, в шлюпке, вплавь и на суше.
class Buddy extends Mate:
	var of: Cellmate

	func drive(q: Person, dt: float) -> Array:
		var p := G.player
		tool = ""
		task = ""
		stride = 0.0
		var on := _craft()
		if on != null:
			# В одной шлюпке: сидит на вёслах.
			ship = null
			post = {}
			q.collision_layer = 0
			q.velocity = Vector3.ZERO
			q.state = "sit"
			task = "row"
			q.global_position = on.global_transform * (Vector3(0.32, 0.18, 0.55) if on is Lighter else (Dinghy.post(on as Vehicle, 1)[0] as Vector3))
			q._yaw = on.global_rotation.y + PI
			var v := on as Vehicle
			if v and p.vehicle == v and p.stick.length() > 0.2:
				v.apply_central_force(-v.global_basis.z * v.mass * 0.35)  # вдвоём ходче
			return [Vector3.ZERO, 0.0]
		var c := G.folk.culprit
		var s := c.squad()
		var deck: Vehicle = p.deck if is_instance_valid(p.deck) and p.deck._len > 7.0 else s.vessel if s and s.sea and not c.me.is_empty() and c.me.held.how != "rope" and p.deck == null and not p.in_water else null
		if is_instance_valid(deck):
			var o := deck.global_transform.affine_inverse() * p.global_position
			if ship != deck or post.is_empty():
				ship = deck
				_goal = {}
				_path = []
				post = {"at": o + Vector3(0, 0, 0.7), "yaw": 0.0}
			var locked: bool = not c.me.is_empty() and c.me.held.step == "in" and c.me.held.how == "hold" and not c.me.held.get("loose", false)
			var want := (Convoy.cell(deck).at as Vector3) + Vector3(0, 0, 0.45) if locked else o
			if (post.at as Vector3).distance_to(want) > (0.1 if locked else 1.3):
				_walk(q, {"at": want, "yaw": 0.0}, dt * 1.25)
			else:
				_goal = {}
				_path = []
				stride = 0.0
				q.state = "sit" if locked else "idle"
				post.yaw = lerp_angle(float(post.yaw), atan2(post.at.x - o.x, post.at.z - o.z), 1.0 - exp(-dt * 4.0))
			q.collision_layer = 0
			q.global_position = deck.global_transform * (post.at as Vector3)
			q._yaw = deck.global_rotation.y + float(post.yaw)
			q.velocity = Vector3.ZERO
			return [Vector3.ZERO, 0.0]
		ship = null
		post = {}
		q.collision_layer = G.LAYER_BODY
		var to := Brain.to(q, p.global_position)
		if to.length() > 60.0 and Rim.blind(q.global_position):
			# Отстал: догоняет из-за укрытия и подходит сам, а не возникает у локтя.
			var near := Rim.behind()
			if near != Vector3.INF:
				q.global_position = near + Vector3(0, 0.3, 0)
				q.reset_physics_interpolation()
		var held: bool = not c.me.is_empty() and c.me.held.step == "in"
		if to.length() < 1.9:
			q.state = "sit" if held else "idle"
			q._yaw = lerp_angle(q._yaw, atan2(-to.x, -to.z), q.lag(0.08))
			return [Vector3.ZERO, 0.0]
		q.state = "walk"
		return [to.normalized(), clampf(to.length() * 1.1, 1.3, 4.6)]

	## На чём сейчас плывёт игрок. null - на судне, вплавь или на суше.
	func _craft() -> Node3D:
		var p := G.player
		var b := Breakaway.now
		if b and is_instance_valid(b):
			if is_instance_valid(b.chaser) and b.chaser.me:
				return b.chaser
			if is_instance_valid(b.boat) and b.step in ["off", "chase", "caught"] and p.global_position.distance_to(b.boat.global_position) < 4.0:
				return b.boat
		var c := G.folk.culprit
		var s := c.squad()
		var r := s.court.convoy.of(c.me) if s and not c.me.is_empty() else null
		if r and is_instance_valid(r.boat) and r.boat.me:
			return r.boat
		for v: Vehicle in [p.vehicle, p.deck]:
			if is_instance_valid(v) and v._len < 7.0:
				return v
		return null
