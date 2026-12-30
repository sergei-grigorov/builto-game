class_name Shot
extends Node3D
## Стрела, пуля или ядро: летит по дуге, втыкается, ранит, ломает.

var kind := "arrow"
var vel := Vector3.ZERO
var dmg := 30.0
var who: Node3D
var mine := false  # ядро с судна игрока
var start := Vector3.INF  # откуда вылетело ядро
var track: Array = []  # дома-модели на его пути, см. Cannonade.track
var _life := 6.0
var _stuck := false


static func fire(from: Vector3, v: Vector3, k: String, damage: float, shooter: Node3D) -> Shot:
	var s := Shot.new()
	s.kind = k
	s.vel = v
	s.dmg = damage
	s.who = shooter
	G.game.add_child(s)
	s.global_position = from
	s.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	if k == "arrow":
		G.model("arrow", s, false)
	elif k == "ball":
		var m := G.model("p_stone0", s, false)
		m.scale = Vector3.ONE * 0.2
	return s


## Влетела в породу, а тела у земли здесь нет: её кусок ещё не поставлен или стреляли из самого склона. Луч этого не видит, и стрела
## летела бы сквозь землю до первой пещеры. Втыкается там, где вошла.
func _bury(a: Vector3, b: Vector3) -> void:
	var at := a
	if G.world.density(a) > 0.2:
		at = Vector3(b.x, G.world.top(b.x, b.z), b.z)
	if kind == "ball":
		_plough(at)
	elif kind == "arrow" and G.rng.randf() < 0.75:
		_leave(at + Vector3(0, 0.15, 0), Vector3(0, 0.2, 0))
	queue_free()


## Ядро ушло в землю: рядом остаётся воронка, а вдали - только столб земли, копать там незачем.
func _plough(at: Vector3) -> void:
	var d := G.player.global_position.distance_to(at)
	if d < 60.0:
		Fx.dust(at, 2.0)
		G.terrain.dig(at, 0.8, 0.45)
	else:
		G.folk.cannonade.puff(at, 2.2, Color("8a6a48"))
	G.snd.at("dig1", at, 4.0)
	var v := Cannonade.whose(at, 90.0) if d < 480.0 else {}
	if not v.is_empty():
		G.folk.cannonade.alarm(v, at, self)


## Деталь постройки, в которую попали.
static func _nearest(at: Vector3) -> Build.Piece:
	var best: Build.Piece = null
	var bd := 1e9
	for id in G.build.structure.near(at, 1.0):
		var p: Build.Piece = G.build.parts.get(id)
		if p:
			var d := (p.xf.affine_inverse() * at).clamp(p.size * -0.5, p.size * 0.5).distance_to(p.xf.affine_inverse() * at)
			if d < bd:
				bd = d
				best = p
	return best


## Оставить стрелу лежать. Стрела игрока - его вещь, где бы ни упала.
func _leave(p: Vector3, v: Vector3) -> void:
	var it := G.loose.drop({"id": "arrow", "n": 1}, p, v)
	if who is Player:
		it.set_meta("own", true)


func _physics_process(dt: float) -> void:
	_life -= dt
	if _life < 0.0:
		queue_free()
		return
	if _stuck:
		return
	vel.y -= (9.8 if kind != "bullet" else 2.0) * dt
	var a := global_position
	var b := a + vel * dt
	if kind != "ball" and vel.length() > 0.1 and absf(vel.normalized().y) < 0.99:
		look_at(b)
	var l := G.water.level(b)
	if l > -900.0 and b.y < l and G.water.covers(b):
		vel *= 0.86
		if a.y >= l:
			Fx.splash(Vector3(b.x, l, b.z), 0.4 if kind != "ball" else 1.6)
		elif kind == "ball" and b.y < l - 1.5:
			queue_free()  # ушло ко дну
			return
	if not is_instance_valid(who):
		who = null  # стрелок мог уйти или погибнуть, пока стрела в воздухе
	var skip: Array[RID] = []
	if who is CollisionObject3D:
		skip.append((who as CollisionObject3D).get_rid())
	if kind == "ball" and G.folk.cannonade.step(self, a, b):
		queue_free()
		return
	var h := G.ray(a, b, G.SOLID | G.LAYER_BODY | G.LAYER_LOOSE, skip)
	var far: float = (h.position as Vector3).distance_to(a) if not h.is_empty() else 1e9
	for q: Variant in (G.fauna.list if kind != "ball" else Cannonade.crowd(a, b)):
		if is_instance_valid(q) and q != who and not q.dead and q.global_position.distance_to(a) < 60.0 and q.struck(a, b) >= 0.0 and q.global_position.distance_to(a) - q.length() < far:
			var on_head: bool = q.at_head(a, b)
			q.hurt(dmg * (Acts.HEAD if on_head else 1.0), a, who, q.head() if on_head else Vector3.INF)
			if kind == "arrow" and G.rng.randf() < 0.6:
				_leave(q.global_position + Vector3(0, 0.6, 0), Vector3.ZERO)
			queue_free()
			return
	for sb in G.folk.seas.beasts:
		if is_instance_valid(sb) and sb.crossed(a, b):
			sb.gored(dmg)
			queue_free()
			return
	if h.is_empty():
		var fish := G.fauna.fish_hit(a, b)
		if fish and kind == "arrow":
			fish.caught(G.player)
			queue_free()
			return
		if G.world.density(b) > 0.2 or G.world.density(a.lerp(b, 0.5)) > 0.2:
			_bury(a, b)
			return
		global_position = b
		return
	global_position = h.position
	var c: Object = h.collider
	if c is Creature or c is Player or c is Person:
		var k := 1.0
		if c is Creature and (c as Creature).at_head(a, b):
			k = Acts.HEAD
		if c is Player:
			(c as Player).hurt(dmg, Lang.t("подстрелили"))
		else:
			c.hurt(dmg * k, a, who)
		queue_free()
		return
	if kind == "ball":
		if c.collision_layer == G.LAYER_TERRAIN:
			_plough(h.position)
			queue_free()
			return
		if G.folk.cannonade.far_off(h.position) and not c is Vehicle:
			var p := _nearest(h.position)
			if p != null:
				G.folk.cannonade.crack(p, h.position, self)
			queue_free()
			return
		Fx.dust(h.position, 2.0)
		G.snd.at("collapse", h.position, 2.0)
		G.build.blast(h.position, 1.5, 320.0)
		var v := Cannonade.whose(h.position, 120.0) if not c is Vehicle and _nearest(h.position) != null and _nearest(h.position).folk > 0 else {}
		if not v.is_empty():
			G.folk.cannonade.alarm(v, h.position, self)
		if c is Vehicle:
			if mine:
				G.folk.hole.struck(c, h.position)
			(c as Vehicle).smash(h.shape, 320.0, h.position)
		queue_free()
		return
	if kind == "bullet":
		Fx.burst(h.position, Color("b9a68a"), 6, 2.0)
		G.build.hit_at(c, h.shape, 12.0)
		queue_free()
		return
	_stuck = true
	_life = 90.0
	G.snd.at("nail", h.position, -10.0)
	if G.rng.randf() < 0.75:
		_leave(h.position + h.normal * 0.15, h.normal * 0.2)
		queue_free()
