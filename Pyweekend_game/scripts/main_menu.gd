extends Control
## Menú principal (escena de inicio del juego).
## - "Jugar": partida nueva -> Nivel 1, donde sale la intro.
##   Si hay una partida guardada, pide pulsar otra vez para confirmar (se borra).
## - "Continuar": solo si hay partida guardada; vuelve a la sala donde estaba.
## - "Salir": solo en escritorio (en la web no se puede cerrar la pestaña).

const PAL := preload("res://scripts/cinematics/cinematic_palette.gd")
const FONT := preload("res://assets/fonts/pixelcraft.ttf")
const TEX_CHURCH := preload("res://assets/sprites/env/battle_bg.png")
const TEX_HERO := preload("res://assets/sprites/player/IDLE PONCHO1.png")
const TEX_FLAME := preload("res://assets/sprites/fx/flame.png")
const FIRST_ROOM := "res://scenes/nivel1_entrada.tscn"

const TITLE := "La última piedra"
const SUBTITLE := "La leyenda de Cantuña"
const CONFIRM_TEXT := "Se borrará tu partida guardada. Pulsa Jugar otra vez."

var _buttons: Array[Button] = []
var _play_btn: Button
var _hint: Label
var _confirm_new := false
var _leaving := false
var _fade: ColorRect


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	get_tree().paused = false
	_build_background()
	_build_title()
	_build_buttons()
	_build_fade()
	AudioManager.play_music("intro", 2.0)  # En la web suena tras el primer clic o tecla


func _build_background() -> void:
	var bg := TextureRect.new()
	var atlas := AtlasTexture.new()
	atlas.atlas = TEX_CHURCH
	atlas.region = Rect2(0, 0, 640, 240)  # Sin el círculo rojo del suelo de combate
	bg.texture = atlas
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.modulate = PAL.CHURCH_DIM
	add_child(bg)

	var shade := ColorRect.new()
	shade.color = Color(PAL.BLACK, 0.45)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(shade)

	# Dos llamas a los lados del título
	for side in [-1, 1]:
		var flame := _flame()
		flame.set_anchors_preset(Control.PRESET_CENTER_TOP)
		flame.position = Vector2(side * 300 - 24, 70)
		add_child(flame)

	# El hijo de Cantuña con el poncho, respirando
	var hero := TextureRect.new()
	var frame := AtlasTexture.new()
	frame.atlas = TEX_HERO
	frame.region = Rect2(0, 0, 32, 32)
	hero.texture = frame
	hero.custom_minimum_size = Vector2(128, 128)
	hero.size = Vector2(128, 128)
	hero.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	hero.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	hero.position = Vector2(-64, -150)
	add_child(hero)
	var frames: int = maxi(1, TEX_HERO.get_width() / 32)
	var t := create_tween().set_loops()
	for i in frames:
		t.tween_callback(func(): frame.region = Rect2(i * 32, 0, 32, 32))
		t.tween_interval(0.2)


func _flame() -> TextureRect:
	var r := TextureRect.new()
	var at := AtlasTexture.new()
	at.atlas = TEX_FLAME
	var h := TEX_FLAME.get_height()
	var n: int = maxi(1, TEX_FLAME.get_width() / h)
	at.region = Rect2(0, 0, h, h)
	r.texture = at
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.size = Vector2(48, 48)
	var t := create_tween().set_loops()
	for i in n:
		t.tween_callback(func(): at.region = Rect2(i * h, 0, h, h))
		t.tween_interval(0.12)
	return r


func _label(text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_override("font", FONT)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", PAL.TEXT_OUTLINE)
	l.add_theme_constant_override("outline_size", 6)
	return l


func _build_title() -> void:
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_CENTER_TOP)
	box.position = Vector2(-300, 60)
	box.size = Vector2(600, 140)
	box.add_child(_label(TITLE, 56, PAL.FLAME_LIGHT))
	box.add_child(_label(SUBTITLE, 26, PAL.TEXT_DIM))
	add_child(box)


func _build_buttons() -> void:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.position = Vector2(-140, -40)
	box.size = Vector2(280, 0)
	add_child(box)

	if GameState.has_save() and GameState.continue_available():
		box.add_child(_button("Continuar", _on_continue))
	_play_btn = _button("Jugar", _on_play)
	box.add_child(_play_btn)
	if OS.get_name() != "Web":
		box.add_child(_button("Salir", func(): get_tree().quit()))
	_buttons[0].grab_focus.call_deferred()

	_hint = _label("", 18, PAL.VOICE_FATHER)
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD
	_hint.custom_minimum_size = Vector2(280, 0)
	box.add_child(_hint)


func _button(text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(280, 56)
	b.add_theme_font_override("font", FONT)
	b.add_theme_font_size_override("font_size", 30)
	b.add_theme_color_override("font_color", PAL.TEXT)
	b.add_theme_color_override("font_hover_color", PAL.FLAME_LIGHT)
	b.add_theme_color_override("font_focus_color", PAL.FLAME_LIGHT)
	b.add_theme_color_override("font_outline_color", PAL.TEXT_OUTLINE)
	b.add_theme_constant_override("outline_size", 4)
	b.add_theme_stylebox_override("normal", _box(PAL.STONE_DARK, PAL.STONE))
	b.add_theme_stylebox_override("hover", _box(PAL.STONE, PAL.FLAME_LIGHT))
	b.add_theme_stylebox_override("focus", _box(PAL.STONE, PAL.FLAME_LIGHT))
	b.add_theme_stylebox_override("pressed", _box(PAL.BRICK, PAL.FLAME_LIGHT))
	b.pressed.connect(action)
	b.mouse_entered.connect(b.grab_focus)
	_buttons.append(b)
	return b


func _box(fill: Color, border: Color) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = fill
	s.border_color = border
	s.set_border_width_all(3)
	return s


func _build_fade() -> void:
	_fade = ColorRect.new()
	_fade.color = PAL.BLACK
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fade)
	create_tween().tween_property(_fade, "color:a", 0.0, 0.8)


func _on_play() -> void:
	if _leaving:
		return
	if GameState.has_save() and not _confirm_new:
		_confirm_new = true
		_hint.text = CONFIRM_TEXT
		return
	GameState.new_game()  # Sin guardado ni bandera: el Nivel 1 muestra la intro
	_leave(func(): get_tree().change_scene_to_file(FIRST_ROOM))


func _on_continue() -> void:
	if _leaving:
		return
	_leave(func(): GameState.continue_game())


func _leave(go: Callable) -> void:
	_leaving = true
	for b in _buttons:
		b.disabled = true
	AudioManager.stop_music(0.8)
	var t := create_tween()
	t.tween_property(_fade, "color:a", 1.0, 0.6)
	t.tween_callback(go)
