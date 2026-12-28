class_name Melt
extends RefCounted
## Смена подробности без щелчка: прежний и новый вид треть секунды делят точки экрана между собой, см. shaders/melt.gdshader.
## Тает только то, что красит house или built: остальное сменяется сразу.

const LAST := 0.35


static func able(n: MultiMeshInstance3D) -> bool:
	var own := n.material_override
	return n.is_inside_tree() and n.is_visible_in_tree() and (own == G.mat("house") or own == G.mat("built") or own == G.mat("clean") or own == G.mat("lite") or own == null and G.noted(n.multimesh.mesh, "plain") != null)


## Проявить узел. then - что сделать, когда он уже виден весь.
static func show(n: MultiMeshInstance3D, then := Callable()) -> void:
	if not able(n):
		if then.is_valid():
			then.call()
		return
	var own := n.material_override
	_run(n, 0.0).tween_callback(func() -> void:
		n.material_override = own
		if then.is_valid():
			then.call())


## Растворить узел и убрать его.
static func away(n: MultiMeshInstance3D) -> void:
	if n.has_meta("melt"):
		(n.get_meta("melt") as Tween).kill()  # не успел проявиться
		n.queue_free()
	elif able(n):
		_run(n, 1.0).tween_callback(n.queue_free)
	else:
		n.queue_free()


## Доиграть сейчас же: прежнего вида, что делил с этим точки, больше нет, и сквозь недопроявленный была бы видна дыра.
static func finish(n: MultiMeshInstance3D) -> void:
	if n.has_meta("melt"):
		(n.get_meta("melt") as Tween).custom_step(LAST * 2.0)  # с запасом: на остатке шага тут же идут и завершающие вызовы


static func _run(n: MultiMeshInstance3D, gone: float) -> Tween:
	n.material_override = G.mat("melt")
	n.set_instance_shader_parameter("melt", Vector2(0.0, gone))
	var t := n.create_tween()
	n.set_meta("melt", t)
	t.tween_method(func(x: float) -> void: n.set_instance_shader_parameter("melt", Vector2(x, gone)), 0.0, 1.0, LAST)
	if gone == 0.0:
		t.tween_callback(n.remove_meta.bind("melt"))
	return t
