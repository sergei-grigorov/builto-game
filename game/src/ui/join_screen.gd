class_name JoinScreen
extends RobScreen
## «Нанимаешься?»: на что соглашаешься и что будет с твоими людьми. В чужую команду вступают только отсюда.

var o: Dictionary = {}


func _ready() -> void:
	_frame(o.who, o.about, o.terms, func() -> float: return 1.0)
	_bar.visible = false
	_say.add_theme_color_override("font_color", Kit.IV)
	var mine := Enlist.fate()
	if mine != "":
		var l := Kit.wrap(mine, 18, Kit.AC)
		_say.add_sibling(l)
	_choice(Lang.t("Да, иду к ним"), Lang.t("Главный там не ты. Уйти можно на экране отряда") if mine != "" else Lang.t("Главный там не ты. Уйти можно в любой день"), _go.bind(o.yes))
	if (o.confess as Callable).is_valid() and not G.folk.culprit.stain().is_empty():
		_choice(Lang.t("Да, и признаться, что ушёл от прежних"), Lang.t("Могут не взять, зато потом не попрекнут"), _go.bind(o.confess))
	if (o.ride as Callable).is_valid():
		_choice(Lang.t("Нет, только пассажиром"), Lang.t("До берега, без службы и без платы"), _go.bind(o.ride), true)
	_choice(Lang.t("Нет"), Lang.t("Останешься сам себе хозяин"), G.hud.close, not (o.ride as Callable).is_valid())


func _go(fn: Callable) -> void:
	G.hud.close()
	fn.call()


func _process(_dt: float) -> void:
	pass
