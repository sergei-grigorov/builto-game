extends RefCounted
## Линейный корабль первого ранга под парусами, с командой: с мостика, с кормы, с носа и сбоку.
var P: Player
var v: Vehicle


var cam: Camera3D


## Снимает своя камера, а игрок стоит у самого борта, невидимый: подробность судна считают от него.
func eye(t: Node, at: Vector3, to: Vector3, n: String, fov := 60.0, wait := 2.0) -> void:
	at.y = maxf(at.y, G.world.water_level(at.x, at.z) + 1.3)
	if cam == null:
		cam = Camera3D.new()
		var c := P.camera
		cam.near = c.near
		cam.far = maxf(c.far, 2000.0)
		cam.cull_mask = c.cull_mask
		cam.environment = c.environment
		cam.attributes = c.attributes
		G.game.add_child(cam)
	cam.fov = fov
	cam.look_at_from_position(at, to)
	cam.make_current()
	P.set_physics_process(false)
	P.deck = null
	var o := v.global_position
	var by := Vector3(at.x - o.x, 0, at.z - o.z)
	P.global_position = at - Vector3(0, P._eye, 0) if by.length() < 34.0 else o + by.normalized() * 24.0 + Vector3(0, 9.0, 0)
	P.reset_physics_interpolation()
	P.yaw = cam.global_rotation.y
	P.pitch = 0.0
	await t.sec(wait)
	cam.make_current()
	cam.reset_physics_interpolation()
	await t.shot(n)


func go(t: Node, _f: Vector3, _Y: RefCounted) -> void:
	P = G.player
	P.spared = true
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.wind = 0.35
	G.sky.time = floorf(G.sky.time) + 0.42
	var c := P.global_position
	var at := Vector3.INF
	# Самое просторное глубокое место поблизости: корабль в полсотни метров и ещё место обойти его кругом.
	var most := 0
	for r: float in [200.0, 300.0, 450.0, 650.0, 900.0, 1200.0, 1600.0, 2100.0]:
		for i in 32:
			var p := c + Vector3(cos(i * TAU / 32.0), 0, sin(i * TAU / 32.0)) * r
			if G.world.height(p.x, p.z) > -7.5:
				continue
			var n := 0
			for k in 60:
				var q := p + Vector3(cos(k * 2.4), 0, sin(k * 2.4)) * (6.0 + k * 1.6)
				n += int(G.world.height(q.x, q.z) < (-6.5 if k < 20 else -1.5))
			if n > most + int(r / 700.0):
				most = n
				at = Vector3(p.x, G.world.water_level(p.x, p.z), p.z)
	print("ЛИНКОР простор ", most, " из 60")
	print("ЛИНКОР место ", at)
	P.set_physics_process(false)
	P.global_position = at + Vector3(45, 9, 45)
	await t.sec(8.0)
	var C: RefCounted = load("res://tests/run_complement.gd").new()
	C.T = t
	C.P = P
	C.vil = G.folk.around(c, 6)[0]
	v = Shipwright.spawn("liner1", Transform3D(Basis.IDENTITY, at + Vector3(0, 0.4, 0)), 3)
	await t.sec(3.0)
	v.moored = true
	C.ship = v
	C.s = G.folk.crew
	C._reset()
	v.set_meta("crew", [40, 74, 118])
	C._fill(118)
	G.folk.crew.store = {"bread": 900}
	await t.sec(16.0)
	G.hud.visible = false
	P.hands.visible = false
	P.body.visible = false
	var b := v.global_transform
	var helm: Build.Piece = null
	for p in v.parts:
		if p.item == "helm":
			helm = p
	print("ЛИНКОР ", b.origin, " штурвал ", helm.xf.origin if helm else Vector3.INF, " крен ", rad_to_deg(b.basis.y.angle_to(Vector3.UP)))
	var h := b * helm.xf.origin if helm else b * Vector3(0, 10, 12)
	var fore := -b.basis.z
	var side := b.basis.x
	await eye(t, h - fore * 2.6 + Vector3(0, 0.9, 0) + side * 0.7, h + fore * 14.0 + Vector3(0, 0.6, 0), "liner_bridge", 72.0, 4.0)
	await eye(t, h + fore * 1.6 + Vector3(0, 1.0, 0) + side * 1.4, h + fore * 22.0 + Vector3(0, -0.6, 0), "liner_bridge2", 72.0)
	# С юта: над штурвалом, вперёд по палубе.
	await eye(t, Vector3(h.x, h.y, h.z) - fore * 9.0 + Vector3(0, 5.2, 0), h + fore * 20.0 + Vector3(0, 2.0, 0), "liner_bridge3", 72.0)
	for e: float in [1.0, -1.0]:
		var g := "r" if e > 0.0 else "l"
		var o := at
		await eye(t, o - fore * 62.0 + side * 30.0 * e + Vector3(0, 1.8, 0), o - fore * 6.0 + Vector3(0, 17.5, 0), "liner_stern_" + g, 48.0)
		await eye(t, o - fore * 48.0 + side * 18.0 * e + Vector3(0, 1.8, 0), o - fore * 16.0 + Vector3(0, 12.0, 0), "liner_stern2_" + g, 56.0)
		await eye(t, o + fore * 68.0 + side * 32.0 * e + Vector3(0, 1.8, 0), o + fore * 8.0 + Vector3(0, 17.5, 0), "liner_bow_" + g, 48.0)
		await eye(t, o + fore * 54.0 + side * 19.0 * e + Vector3(0, 1.8, 0), o + fore * 18.0 + Vector3(0, 12.0, 0), "liner_bow2_" + g, 56.0)
		await eye(t, o + side * 78.0 * e + Vector3(0, 5.0, 0), o + Vector3(0, 20.5, 0), "liner_side_" + g, 38.0)
