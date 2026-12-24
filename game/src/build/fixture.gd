class_name Fixture
extends Node3D
## Светильники, стоящие в постройке: то, что живёт своей жизнью.

var piece: Build.Piece
var _light: Glow
var _tick := 0.0


static func make(p: Build.Piece) -> Fixture:
	var f := Fixture.new()
	f.piece = p
	f.transform = p.xf
	if p.fix == "lashed":
		Cargo.lashed_view(p, f)
	elif p.fix == "sling":
		Berth.view(p, f)
	return f


static func lamp_def(p: Build.Piece) -> Dictionary:
	return Items.get_def(p.item).get("light", {})


func _process(dt: float) -> void:
	_tick -= dt
	if _tick > 0.0 or piece.fix != "lamp":
		return
	_tick = 0.3 + randf() * 0.1
	var on: bool = piece.data.get("on", true) and piece.data.get("left", 1.0) > 0.0
	if on:
		piece.data.left = float(piece.data.get("left", 1.0)) - 0.35 / float(Items.get_def(piece.item).get("burn", 3000.0))
		if piece.data.left <= 0.0:
			G.snd.at("hiss", global_position, -16.0)
	var near := G.player.global_position.distance_to(global_position) < 40.0
	if on and near:
		var d := lamp_def(piece)
		if _light == null:
			_light = Glow.make(self, d.c, d.r, 1.0, d.get("at", Vector3(0, 0.16, 0)))
		_light.power = float(d.e) * lerpf(0.35, 1.0, G.sky.night) * randf_range(0.94, 1.04)
	elif _light:
		_light.queue_free()
		_light = null
