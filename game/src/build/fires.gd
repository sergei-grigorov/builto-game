class_name Fires
extends Node3D
## Все огни мира, пожары и молнии.

var list: Array[Fire] = []
var burning: Dictionary = {}  # id детали -> {t, node}
var _tick := 0.0


func make(p: Vector3, kind: String, yaw := 0.0) -> Fire:
	var f := Fire.new()
	f.kind = kind
	add_child(f)
	f.global_position = p
	f.rotation.y = yaw
	f.rebuild()
	list.append(f)
	return f


func drop(f: Fire) -> void:
	list.erase(f)
	f.queue_free()


func near_lit(p: Vector3, r: float) -> Fire:
	var best: Fire = null
	var bd := r
	for f in list:
		if f.lit and f.global_position.distance_to(p) < bd:
			bd = f.global_position.distance_to(p)
			best = f
	return best


## Тепло от огней рядом, градусы.
func warmth(p: Vector3) -> float:
	var t := 0.0
	for f in list:
		if f.lit:
			t += clampf(1.0 - f.global_position.distance_to(p) / 6.5, 0.0, 1.0) * (f.temp / 620.0) * 26.0
	return minf(t, 34.0)


func _process(dt: float) -> void:
	_tick -= dt
	if _tick > 0.0:
		return
	_tick = 1.0
	for id: int in burning.keys():
		var q: Dictionary = burning[id]
		var p: Build.Piece = G.build.parts.get(id)
		if p == null:
			part_gone(id)
			continue
		if G.sky.rain > 0.3 and _open_sky(p.xf.origin):
			q.t += 4.0
			if G.rng.randf() < 0.3:
				part_gone(id)
				continue
		q.t -= 1.0
		if G.rng.randf() < 0.05:
			for nb in G.build.structure.neighbors(id):
				var np: Build.Piece = G.build.parts.get(nb)
				if np and Items.STUFF[np.stuff].burn and G.rng.randf() < 0.4:
					ignite_part(np)
		if q.t <= 0.0:
			G.build.spill(p)
			G.build.remove(id)
			Fx.dust(p.xf.origin, 0.9, Color("4a4644"))


func _open_sky(p: Vector3) -> bool:
	return G.ray(p + Vector3(0, 0.4, 0), p + Vector3(0, 14, 0), G.LAYER_BUILD | G.LAYER_TERRAIN).is_empty()


func ignite_part(p: Build.Piece) -> void:
	if burning.has(p.id) or not Items.STUFF[p.stuff].burn or burning.size() > 40:
		return
	var n := Node3D.new()
	add_child(n)
	n.global_position = p.xf.origin
	var k := clampi(int(p.size.x / 0.8), 1, 4)
	for i in k:
		var f := G.model("flame", n, false)
		f.position = p.xf.basis.x * ((i + 0.5) / k - 0.5) * p.size.x
		f.scale = Vector3.ONE * 1.3
	if burning.size() < 4:
		var l := OmniLight3D.new()
		l.light_color = Color(1, 0.6, 0.25)
		l.light_energy = 2.4
		l.omni_range = 8.0
		n.add_child(l)
	burning[p.id] = {"t": clampf(p.size.x * p.size.y * p.size.z * 160.0, 14.0, 60.0), "node": n}
	G.snd.at("ignite", p.xf.origin)
	if burning.size() == 1:
		G.say("Горит постройка! Лей воду", "bad")


func part_gone(id: int) -> void:
	if burning.has(id):
		burning[id].node.queue_free()
		burning.erase(id)


func douse(p: Vector3, r: float) -> bool:
	var any := false
	for id: int in burning.keys():
		if (burning[id].node as Node3D).global_position.distance_to(p) < r + 1.0:
			part_gone(id)
			any = true
	for f in list:
		if f.lit and f.global_position.distance_to(p) < r:
			f.put_out()
			any = true
	if any:
		G.snd.at("hiss", p)
		Fx.dust(p, 1.2, Color("e6e6e6"))
	return any


func strike(p: Vector3) -> void:
	p.y = G.world.top(p.x, p.z)
	Fx.burst(p + Vector3(0, 1, 0), Color("fff3c0"), 24, 7.0, 0.08, 2.0)
	G.build.blast(p, 2.5, 60.0)
	for id in G.build.structure.near(p, 4.0):
		if G.build.parts.has(id):
			ignite_part(G.build.parts[id])
	if G.player.global_position.distance_to(p) < 3.0:
		G.player.hurt(45.0, "ударило молнией")


func save() -> Array:
	var out := []
	for f in list:
		out.append(f.save())
	return out


func restore(a: Array) -> void:
	for q: Dictionary in a:
		var f := make(G.vec(q.p), q.kind, q.get("yaw", 0.0))
		f.restore(q)
