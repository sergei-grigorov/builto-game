class_name Feud
extends RefCounted
## Обиды. Ударил жителя - он и его семья это запомнят и начнут пакостить, когда ты не смотришь: подрубят брёвна, разобьют
## кладку молотком, пробьют борт. Застал - убегут. Поймал - прогони или помирись.

const EVERY := 0.16  # суток между вылазками
const OWN := 10  # меньше деталей - ещё не постройка

var _tick := 5.0
var _busy: Person = null


## Запомнить обиду. i - номер жителя, домочадцы мстят вместе с ним.
static func add(q: Person, k: int) -> void:
	var list: Array = q.village.get_or_add("feuds", [])
	for f: Dictionary in list:
		if f.i == q.index:
			f.lvl = mini(int(f.lvl) + k, 6)
			f.next = minf(float(f.next), G.sky.time + EVERY)
			return
	list.append({"i": q.index, "lvl": k, "next": G.sky.time + EVERY * 0.6, "role": q.role, "name": q.pname})


static func of(q: Person) -> Dictionary:
	for f: Dictionary in q.village.get("feuds", []):
		if f.i == q.index:
			return f
	return {}


static func settle(q: Person) -> void:
	var list: Array = q.village.get("feuds", [])
	for i in range(list.size() - 1, -1, -1):
		if list[i].i == q.index:
			list.remove_at(i)


func tick(dt: float) -> void:
	_tick -= dt
	if _tick > 0.0:
		return
	_tick = 4.0
	if is_instance_valid(_busy) and _busy.brain is Spoiler:
		return
	_busy = null
	for k: String in G.folk.villages:
		var v: Dictionary = G.folk.villages[k]
		for f: Dictionary in v.get("feuds", []):
			if G.sky.time < float(f.next) or int(f.lvl) <= 0 or G.flat(v.p).distance_to(G.flat(G.player.global_position)) > 520.0:
				continue
			var t := pick()
			if t.is_empty():
				return
			f.next = G.sky.time + EVERY * G.rng.randf_range(0.8, 1.6)
			send(v, f, t)
			return


## Цель: своя постройка или судно игрока рядом, на которые он сейчас не смотрит.
func pick() -> Dictionary:
	var me := G.player.global_position
	var may := []
	var own := 0
	for id in G.build.structure.near(me, 46.0):
		var p: Build.Piece = G.build.parts.get(id)
		if p == null or p.folk > 0:
			continue
		own += 1
		if p.fix != "" or p.data.has("poly") or p.xf.origin.distance_to(me) < 9.0 or not (p.stuff in ["wood", "stone", "brick", "adobe"]):
			continue
		# Достают только то, до чего дотянутся с земли.
		if p.xf.origin.y - G.world.top(p.xf.origin.x, p.xf.origin.z) > 1.9:
			continue
		may.append(p)
	if own >= OWN and not may.is_empty():
		for n in 10:
			var p: Build.Piece = may[G.rng.randi() % may.size()]
			if not Brain.seen(p.xf.origin):
				return {"p": p, "at": p.xf.origin}
	for n: Node in G.game.vehicles.get_children():
		var v := n as Vehicle
		if v == null or v.lost or v.sunk or v.berth != Vector3.INF or v._room < 0.5:
			continue
		var d := v.global_position.distance_to(me)
		if d < 12.0 or d > 60.0 or G.player.deck == v or Brain.seen(v.global_position):
			continue
		return {"v": v, "at": v.global_position}
	return {}


func send(v: Dictionary, f: Dictionary, t: Dictionary) -> Person:
	var b := Spoiler.new()
	b.feud = f
	b.quota = 1 + mini(int(f.lvl), 3)
	b.aim(t)
	# Свой живёт рядом - идёт сам, иначе приходит издалека. Мстит то сам обиженный, то кто-то из семьи.
	var kin: bool = G.rng.randf() < 0.35
	for q in G.folk.people:
		if q.village == v and not q.kid and q.brain == null and (q.index == int(f.i)) != kin and (not kin or q.home.distance_to(_home_of(v, f)) < 1.0):
			if q.global_position.distance_to(t.at) < 90.0 and not Brain.seen(q.global_position, 30.0):
				q._drop_steps()
				q.brain = b
				_busy = q
				return q
	var out: Vector3 = ((t.at as Vector3) - G.player.global_position) * Vector3(1, 0, 1)
	out = out.normalized() if out.length() > 0.5 else Vector3.RIGHT
	for i in 9:
		var p: Vector3 = (t.at as Vector3) + out.rotated(Vector3.UP, (i + 1) / 2 * 0.4 * (1 if i % 2 else -1)) * 24.0
		if G.world.water_level(p.x, p.z) > -900.0 or Brain.seen(Vector3(p.x, G.world.top(p.x, p.z) + 1.0, p.z)):
			continue
		_busy = Brain.spawn(v, int(f.i) + (3 if kin else 0), str(f.role), p, b)
		_busy.index = int(f.i)
		return _busy
	return null


func _home_of(v: Dictionary, f: Dictionary) -> Vector3:
	for q in G.folk.people:
		if q.village == v and q.index == int(f.i):
			return q.home
	return Vector3.INF


## Вредитель за делом.
class Spoiler extends Brain:
	var feud: Dictionary
	var quota := 2
	var part: Build.Piece = null
	var ship: Vehicle = null
	var spot := Vector3.ZERO
	var hits := 0
	var noticed := 0.0
	var run := false
	var _beat := 0.0
	var _life := 0.0
	var _said := false
	var _nigh := 0.0  # сколько уже подходит вплотную

	func aim(t: Dictionary) -> void:
		_nigh = 0.0
		part = t.get("p")
		ship = t.get("v")
		spot = t.at
		hits = 0

	func _alive() -> bool:
		return is_instance_valid(ship) and not ship.lost if ship else part != null and G.build.parts.get(part.id) == part

	func label(q: Person) -> String:
		return "%s: %s" % [q.pname, Lang.t("убегает") if run else Lang.t("вредит тебе")]

	func options(a: Acts, q: Person) -> bool:
		var b := G.player.bag
		var h := b.hand()
		a.list.append(Acts.act(Lang.t("Прогнать"), "@hand", "", 0.0, func() -> void:
			feud.lvl = maxi(0, int(feud.lvl) - 2)
			feud.next = G.sky.time + 1.5
			G.say(Lang.t("%s: ладно, ухожу. Но я этого не забуду") % q.pname)
			_flee(q)))
		if h.has("id") and (Items.get_def(h.id).has("food") or h.id == "coin" and int(h.n) >= 10):
			var n := 10 if h.id == "coin" else 1
			a.list.append(Acts.act(Lang.t("Помириться: отдать %s") % Lang.low(Items.title(h.id)), h.id, "put", 0.6, func() -> void:
				b.use_hand(n)
				Feud.settle(q)
				(q.village.feuds as Array).erase(feud)  # пришёл родственник - мир со всей семьёй
				G.folk.thanks(q.village, 10.0)
				G.say(Lang.t("%s: мир. Больше не трону") % q.pname, "ok")
				done = true))
		else:
			a.label += Lang.t("\nВозьми в руки еду или 10 монет, чтобы помириться")
		return true

	func hurt(q: Person, _who: Node3D) -> void:
		_flee(q)

	func _flee(q: Person) -> void:
		run = true
		tool = ""
		task = ""
		_life = 0.0
		if not _said:
			_said = true
			var what := Lang.t("борт судна") if ship else Lang.t("кладку") if part and part.stuff != "wood" else Lang.t("твою стену")
			G.say(Lang.t("%s ломал %s! Догони, пока не ушёл") % [q.pname, what], "bad")

	func drive(q: Person, dt: float) -> Array:
		_life += dt
		var me := G.player.global_position
		if run:
			var away := (q.global_position - me) * Vector3(1, 0, 1)
			if away.length() > 46.0 or _life > 25.0 and not Brain.seen(q.global_position):
				done = true
			return [away.normalized(), 4.3]
		if Brain.seen(q.global_position + Vector3(0, 1.2, 0), 24.0) or me.distance_to(q.global_position) < 5.0:
			noticed += dt
			if noticed > 0.7:
				_flee(q)
		else:
			noticed = maxf(0.0, noticed - dt * 0.5)
		if _life > 90.0:
			done = true
		if quota <= 0:
			tool = ""
			task = ""
			var away := (q.global_position - me) * Vector3(1, 0, 1)
			if away.length() > 40.0 or _life > 60.0:
				done = true
			return [away.normalized(), 2.4]
		if not _alive():
			quota -= 1
			_next(q)
			return [Vector3.ZERO, 0.0]
		if ship:
			spot = ship.global_position
		var d := Brain.to(q, spot)
		var near: float = 1.5 if part else ship._wide * 0.5 + 1.6
		if d.length() > near + 0.3:
			task = ""
			if ship and G.world.water_level(q.global_position.x, q.global_position.z) > -900.0:
				return [d.normalized(), 1.4]
			return [d.normalized(), 2.8]
		if part and d.length() > 0.4 and not Toil.something(q, spot, false, false):
			# Рукой ещё не достать: ближе. Не подойти совсем - ломает что-нибудь другое, а не бьёт воздух.
			_nigh += dt
			if _nigh > 4.0:
				quota -= 1
				_next(q)
			return [d.normalized(), 1.3]
		q._yaw = lerp_angle(q._yaw, atan2(-d.x, -d.z), q.lag(0.2))
		var wood := ship != null or part.stuff == "wood"
		tool = Folk.arm(q.village, "axe" if wood else "hammer")
		task = "chop" if wood else "build"
		_beat += dt
		if _beat > 1.15:
			_beat = 0.0
			hits += 1
			_strike(q, wood)
		return [Vector3.ZERO, 0.0]

	func _strike(q: Person, wood: bool) -> void:
		var at := q.global_position + Vector3(0, 1.0, 0)
		if ship:
			var c := ship.global_position + (q.global_position - ship.global_position) * Vector3(1, 0, 1) * 0.6
			G.snd.any("chop", 3, at, 2.0)
			if hits >= 6:
				var best: Build.Piece = null
				for p in ship.parts:
					if p.data.get("form", "skin") == "skin" and Vehicle._planky(p) and (best == null or (ship.global_transform * p.xf.origin).distance_to(at) < (ship.global_transform * best.xf.origin).distance_to(at)):
						best = p
				if best:
					var o := ship.global_transform * best.xf.origin
					if not ship.breach(o, 0.34):
						best.hp = 0.0
						ship._burst(best)
				quota = 0
			Fx.burst(c, Color("e3b878"), 6, 2.0)
			return
		var o := part.xf.affine_inverse() * at
		var hit := part.xf * Vector3(clampf(o.x, -part.size.x * 0.42, part.size.x * 0.42), 0, 0)
		if wood:
			G.snd.any("chop", 3, hit)
			Fx.burst(hit, Color("e3b878"), 9, 2.2)
			if G.build.chew(part, hit, 0.16 + 0.06 * Folk.tier(q.village)):
				G.loose.drop({"id": "stick", "n": 1}, hit)
				quota -= 1
				_next(q)
		else:
			G.snd.any("pick", 3, hit)
			Fx.burst(hit, Color("b8a79c"), 9, 2.2)
			G.build.hit_piece(part, 16.0 + 8.0 * Folk.tier(q.village))

	## Следующая деталь рядом с прежней.
	func _next(q: Person) -> void:
		hits = 0
		if ship or quota <= 0:
			quota = mini(quota, 0) if ship else quota
			return
		var best: Build.Piece = null
		var bd := 5.0
		for id in G.build.structure.near(q.global_position + Vector3(0, 0.8, 0), 4.0):
			var p: Build.Piece = G.build.parts.get(id)
			if p and p.folk == 0 and p.fix == "" and not p.data.has("poly") and p.size.x > 0.4 and p.stuff in ["wood", "stone", "brick", "adobe"]:
				var d := absf(p.xf.origin.y - q.global_position.y - 0.9) * 2.0 + G.flat(p.xf.origin - q.global_position).length()
				if d < bd:
					bd = d
					best = p
		if best == null:
			quota = 0
			return
		part = best
		spot = best.xf.origin
