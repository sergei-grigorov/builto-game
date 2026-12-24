class_name TextScreen
extends Control
## Надпись на табличке или страницы книги.

var _kind := "sign"
var _st: Dictionary
var _piece: Build.Piece
var _e: TextEdit


func setup(kind: String, arg: Variant) -> void:
	_kind = kind
	if kind == "sign":
		_piece = arg
	else:
		_st = arg


func _ready() -> void:
	var c := CenterContainer.new()
	c.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	c.offset_bottom = -250 if OS.has_feature("mobile") else 0
	add_child(c)
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(760, 300 if _kind == "sign" else 420)
	c.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	p.add_child(v)
	v.add_child(Kit.label(Lang.t("Табличка") if _kind == "sign" else Lang.t("Книга"), 22, Kit.IV, true))
	_e = TextEdit.new()
	_e.size_flags_vertical = SIZE_EXPAND_FILL
	_e.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_e.placeholder_text = Lang.t("Напиши что-нибудь")
	_e.text = _piece.data.get("text", "") if _kind == "sign" else _st.get("text", "")
	v.add_child(_e)
	v.add_child(Kit.button(Lang.t("Готово"), func() -> void:
		if _kind == "sign":
			_piece.data.text = _e.text.left(120)
		else:
			_st.text = _e.text.left(6000)
		G.snd.ui("page")
		G.hud.close(), true))
