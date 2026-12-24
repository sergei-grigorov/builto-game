class_name Magma
extends Node3D
## Жизнь лавы: пузыри, искры, отсвет на стенах и то, что в неё упало.

const LEVEL := -44.0  # подземное море

var _t := 0.0
var _burn := 0.0
var _boom := 3.0
var _pots: Array = []  # пузыри: [узел, возраст, сколько живёт, размер]
var _glows: Array[Glow] = []
var _mesh: SphereMesh


## Где поверхность лавы над этим местом; -1000 - лавы нет.
static func level(p: Vector3) -> float:
	if p.y < LEVEL + 6.0:
		return LEVEL
	if p.y < 40.0:
		return -1000.0
	return G.world.column(p.x, p.z).lava


## По пояс или глубже: из лавы еле выбираются.
static func covers(p: Vector3) -> bool:
	return p.y < level(p)


func _process(dt: float) -> void:
	if G.player == null or not G.player.active:
		return
	var near: Array = []
	for k: Vector3i in G.terrain._lava:
		var n: Variant = G.terrain._lava[k]
		if is_instance_valid(n) and (n as Node3D).global_position.distance_to(G.player.global_position) < 34.0:
			near.append(n)
	visible = not near.is_empty()
	for i in range(_pots.size() - 1, -1, -1):
		var q: Array = _pots[i]
		q[1] += dt
		var k: float = q[1] / q[2]
		if k >= 1.0:
			var at: Vector3 = q[0].global_position
			Fx.burst(at + Vector3(0, q[3] * 0.4, 0), Color("ffb340"), 9, 1.6 + q[3] * 3.0, 0.045 + q[3] * 0.07, 1.6)
			G.snd.at("bubble", at, -9.0 + q[3] * 8.0, -0.45)
			q[0].queue_free()
			_pots.remove_at(i)
		else:
			# Надувается, дрожит и лопается.
			var s: float = q[3] * (1.0 - pow(1.0 - k, 2.2)) * (1.0 + 0.05 * sin(k * 40.0) * k)
			q[0].scale = Vector3(s, s * (0.55 + 0.35 * k), s)
	if near.is_empty():
		for g in _glows:
			g.power = 0.0
		return
	_t -= dt
	if _t < 0.0:
		_t = G.rng.randf_range(0.12, 0.45)
		var at := _spot(near, 18.0)
		if at != Vector3.INF:
			if G.rng.randf() < 0.3:
				Fx.burst(at, Color("ff8a2a"), 5, 1.5, 0.028, 1.6)
			else:
				_pot(at)
	_boom -= dt
	if _boom < 0.0:
		_boom = G.rng.randf_range(5.0, 11.0)
		var at := _spot(near, 26.0)
		if at != Vector3.INF:
			G.snd.at("rumble", at, -10.0, -0.4)
	_shine(near, dt)
	_burn -= dt
	if _burn < 0.0:
		_burn = 0.25
		_eat()


## Случайное открытое место на лаве поблизости.
func _spot(near: Array, r: float) -> Vector3:
	for i in 6:
		var n: Node3D = near[G.rng.randi() % near.size()]
		var h := Terrain.CHUNK * 0.5
		var p := n.global_position + Vector3(G.rng.randf_range(-h, h), 0, G.rng.randf_range(-h, h))
		if p.distance_to(G.player.global_position) < r and G.world.density(p + Vector3(0, 0.35, 0)) < 0.0 and G.world.density(p - Vector3(0, 0.1, 0)) < 0.0:
			return p
	return Vector3.INF


func _pot(at: Vector3) -> void:
	if _pots.size() > 14:
		return
	if _mesh == null:
		_mesh = SphereMesh.new()
		_mesh.radius = 1.0
		_mesh.height = 2.0
		_mesh.radial_segments = 10
		_mesh.rings = 5
		_mesh.material = Fx._flat(Color("f0621c"), 1.0)
	var m := MeshInstance3D.new()
	m.mesh = _mesh
	m.scale = Vector3.ONE * 0.01
	Shade.cast(m, false)
	add_child(m)
	m.global_position = at
	_pots.append([m, 0.0, G.rng.randf_range(0.5, 1.3), G.rng.randf_range(0.10, 0.38)])


## Два отсвета у ближней лавы: стены и свод над ней дышат рыжим.
func _shine(near: Array, dt: float) -> void:
	while _glows.size() < 2:
		_glows.append(Glow.make(self, Color("ff6a22"), 15.0, 0.0))
	near.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.global_position.distance_squared_to(G.player.global_position) < b.global_position.distance_squared_to(G.player.global_position))
	for i in 2:
		var g := _glows[i]
		if i >= near.size():
			g.power = 0.0
			continue
		var to: Vector3 = (near[i] as Node3D).global_position + Vector3(0, 1.4, 0)
		if g.power <= 0.01:
			g.global_position = to
		g.global_position = g.global_position.lerp(to, 1.0 - exp(-dt * 1.5))
		g.power = lerpf(g.power, 1.15 + 0.18 * sin(Time.get_ticks_msec() * 0.0021 + i * 2.0), 1.0 - exp(-dt * 2.0))


## Упавшее в лаву сгорает: дерево и еда вспышкой, камень и железо медленно тонут.
func _eat() -> void:
	for n: Node in G.loose.get_children():
		var b := n as LooseItem
		if b == null or b.is_queued_for_deletion():
			continue
		var l := level(b.global_position)
		if b.global_position.y > l + b.size().y * 0.4:
			continue
		var d: Dictionary = Items.get_def(b.st.id)
		b.linear_velocity = Vector3(0, -0.35, 0)
		if d.has("fuel") or d.has("food") or b.global_position.y < l - 0.5:
			Fx.burst(Vector3(b.global_position.x, l + 0.1, b.global_position.z), Color("ffa030"), 18, 2.6, 0.07, 1.6)
			Fx.dust(Vector3(b.global_position.x, l + 0.5, b.global_position.z), 0.8, Color("5a4a4c"))
			G.snd.at("hiss", b.global_position, -2.0, -0.2)
			b.queue_free()
	for c in G.fauna.near(G.player.global_position, 30.0):
		if c.has_method("hurt") and covers(c.global_position + Vector3(0, 0.1, 0)):
			c.call("hurt", 40.0, c.global_position, null)
