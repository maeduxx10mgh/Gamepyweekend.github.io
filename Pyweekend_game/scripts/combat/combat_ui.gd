## Pantalla de combate por turnos con los personajes a la vista y animaciones de ataque.
## Se construye entera por código: no necesita .tscn.
##
## Uso (ver demo_room.gd):
##     var ui := CombatUI.new()
##     ui.setup(mi_enemy_data)          # opcional; sin esto usa el Diablito por defecto
##     add_child(ui)
##     var result: int = await ui.finished   # TurnCombat.Result.VICTORY / DEFEAT / FLED / RETREAT
##
## Teclado: flechas para elegir acción, Enter/Espacio para confirmar. También funciona con ratón.
##
## Imágenes que usa (carpeta assets/sprites):
##   player/IDLE PONCHO1.png, player/RUN PONCHO3.png  (hojas 4x4 de 32x32; fila 2 = izq, fila 3 = der)
##   La imagen del enemigo sale de su EnemyData (sprite_sheet y cuadros); ver enemy_catalog.gd
##   fx/*.png            (dardo, dardo de fuego, frasco, golpe, salpicadura, llamas, escudo, susto)
##   env/battle_bg.png   (fondo 640x360)
class_name CombatUI
extends CanvasLayer

signal finished(result: int)

const DOUBLE_WINDOW := 0.4   ## Segundos (mientras vuela el 1.er frasco) para pulsar otra vez y hacer ataque doble
const FLASK_TIME := 0.55     ## Lo que tarda un frasco en llegar al enemigo

const SPRITES := "res://assets/sprites/"
const FRAME := Vector2(32, 32)
const FONT_PATH := "res://assets/fonts/pixelcraft.ttf"  ## Fuente propia estilo Minecraft (usar tamaños 20, 30, 40...)
const ROW_LEFT := 2    ## Fila de la hoja del poncho que mira a la izquierda
const ROW_RIGHT := 3   ## Fila que mira a la derecha

var _enemy_data: EnemyData
var _hints: Array[String] = []
var _hint_label: Label
var _manager: TurnCombat
var _result: int = TurnCombat.Result.FLED
var _flask_window_open: bool = false   ## true un instante tras lanzar el 1.er frasco: permite el ataque doble
var _double_requested: bool = false
var _last_num_msec: int = 0         ## Para apilar los números de daño que salen casi a la vez
var _num_stack: int = 0
var _busy: bool = false      ## true mientras corre una animación: bloquea los botones
var _font: FontFile
var _unit: float = 5.0       ## Cuántos píxeles de pantalla mide 1 píxel de sprite

# Escenario
var _stage: Node2D
var _player: AnimatedSprite2D
var _enemy: AnimatedSprite2D
var _enemy_flame: AnimatedSprite2D
var _shield: Sprite2D
var _player_shadow: Polygon2D
var _enemy_shadow: Polygon2D
var _player_home: Vector2
var _enemy_home: Vector2

# Interfaz
var _enemy_bar: PixelHealthBar
var _enemy_status: Label
var _intent_label: Label
var _player_bar: PixelHealthBar
var _player_status: Label
var _actions_box: GridContainer
var _end_box: HBoxContainer
var _continue_button: Button
var _quit_button: Button
var _buttons: Dictionary = {}  # id de acción -> Button


## hints: texto de ayuda por turno (el elemento 0 sale en el turno 1). Vacío = sin ayuda.
func setup(enemy_data: EnemyData, hints: Array[String] = []) -> void:
	_enemy_data = enemy_data
	_hints = hints


func _ready() -> void:
	layer = 20
	if _enemy_data == null:
		_enemy_data = EnemyData.new()

	_load_font()
	_build_background()
	_build_stage()
	_build_ui()
	_layout()
	get_viewport().size_changed.connect(_layout)

	_manager = TurnCombat.new(_enemy_data)
	_manager.hit.connect(_on_hit)
	_manager.changed.connect(_refresh)
	_manager.state_changed.connect(_on_state_changed)
	_manager.finished.connect(_on_finished)
	_manager.start()
	_focus_first_action()


func _process(_delta: float) -> void:
	# Las sombras siguen a los personajes cuando se mueven.
	_player_shadow.position = _player.position + Vector2(0, -1.0 * _unit)
	_enemy_shadow.position = _enemy.position + Vector2(0, -1.0 * _unit)


# ================================================================ Construcción

func _build_background() -> void:
	var bg := TextureRect.new()
	bg.texture = load(SPRITES + "env/battle_bg.png")
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _build_stage() -> void:
	_stage = Node2D.new()
	_stage.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(_stage)

	_player_shadow = _make_shadow()
	_enemy_shadow = _make_shadow()

	# --- Jugador (el poncho), mirando a la derecha ---
	var idle_tex: Texture2D = load(SPRITES + "player/IDLE PONCHO1.png")
	var run_tex: Texture2D = load(SPRITES + "player/RUN PONCHO3.png")
	var pf := SpriteFrames.new()
	_add_anim(pf, "idle", idle_tex, _row_cells(ROW_RIGHT), FRAME, 5.0, true)
	_add_anim(pf, "run_right", run_tex, _row_cells(ROW_RIGHT), FRAME, 10.0, true)
	_add_anim(pf, "run_left", run_tex, _row_cells(ROW_LEFT), FRAME, 10.0, true)
	_player = AnimatedSprite2D.new()
	_player.sprite_frames = pf
	_player.offset = Vector2(0, -16)  # el origen queda en los pies
	_stage.add_child(_player)
	_player.play("idle")

	# --- Enemigo (la imagen y los cuadros salen de EnemyData) ---
	var fs := Vector2(_enemy_data.frame_size)
	var enemy_tex: Texture2D = _enemy_data.sprite_sheet
	if enemy_tex == null:
		enemy_tex = load(SPRITES + "enemys/DiablitoRojo.png")
	var idle: Array[Vector2i] = _enemy_data.idle_cells
	if idle.is_empty():
		idle = _row_cells(1)
	var ef := SpriteFrames.new()
	_add_anim(ef, "idle", enemy_tex, idle, fs, _enemy_data.idle_fps, true)
	_add_anim(ef, "windup", enemy_tex, _cells_or(_enemy_data.windup_cells, idle[0]), fs, 1.0, true)
	_add_anim(ef, "strike", enemy_tex, _cells_or(_enemy_data.strike_cells, idle[mini(1, idle.size() - 1)]), fs, 1.0, true)
	_add_anim(ef, "hurt", enemy_tex, _cells_or(_enemy_data.hurt_cells, idle[0]), fs, 1.0, true)
	if not _enemy_data.death_cells.is_empty():
		_add_anim(ef, "death", enemy_tex, _enemy_data.death_cells, fs, 6.0, false)
	_enemy = AnimatedSprite2D.new()
	_enemy.sprite_frames = ef
	_enemy.offset = Vector2(0.0, -fs.y / 2.0)
	_stage.add_child(_enemy)
	_enemy.play("idle")

	# Llamas (hijas del enemigo, para que lo sigan) y escudo (hijo del jugador)
	_enemy_flame = _make_anim_sprite("fx/flame.png", Vector2(16, 24), 4, 8.0, true)
	_enemy.add_child(_enemy_flame)
	_enemy_flame.scale = Vector2.ONE * (fs.y / 32.0) * 0.9
	_enemy_flame.position = Vector2(0.0, -0.45 * fs.y)
	_enemy_flame.visible = false

	_shield = Sprite2D.new()
	_shield.texture = load(SPRITES + "fx/shield.png")
	_player.add_child(_shield)
	_shield.position = Vector2(0, -14)
	_shield.scale = Vector2(0.9, 0.9)
	_shield.visible = false


func _build_ui() -> void:
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 16)
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 8)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(root)

	# --- Fila de arriba: vida del jugador (izq) y del enemigo (der), SIN marcos ---
	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(top)

	var player_box := VBoxContainer.new()
	player_box.custom_minimum_size = Vector2(400, 0)
	top.add_child(player_box)
	_make_name_tag(player_box, "Hijo de Cantuña")
	_player_bar = _make_bar(player_box, PlayerStats.max_hp)
	_player_status = _make_label(player_box, 20)

	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(gap)

	var enemy_box := VBoxContainer.new()
	enemy_box.custom_minimum_size = Vector2(400, 0)
	top.add_child(enemy_box)
	_make_name_tag(enemy_box, _enemy_data.display_name)
	_enemy_bar = _make_bar(enemy_box, _enemy_data.max_hp)
	_enemy_status = _make_label(enemy_box, 20)
	_intent_label = _make_label(enemy_box, 20)
	_intent_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.4))

	# --- Hueco central: aquí se ven los personajes (el escenario está detrás) ---
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(spacer)

	# --- Ayuda del turno (tutorial), encima de los botones ---
	_hint_label = _make_label(root, 20)
	_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint_label.add_theme_color_override("font_color", Color(0.6, 0.9, 1.0))

	# --- Panel de abajo: solo los botones ---
	var bottom := _make_panel(root, 0)
	bottom.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var holder := VBoxContainer.new()
	bottom.add_child(holder)

	_actions_box = GridContainer.new()
	_actions_box.columns = 3
	_actions_box.add_theme_constant_override("h_separation", 10)
	_actions_box.add_theme_constant_override("v_separation", 10)
	holder.add_child(_actions_box)
	for id: String in TurnCombat.ACTION_ORDER:
		var button := Button.new()
		_style_button(button, id, 96)
		button.pressed.connect(_on_action_pressed.bind(id))
		_actions_box.add_child(button)
		_buttons[id] = button


	# Botones del final del combate (Continuar / Jugar de nuevo / Salir)
	_end_box = HBoxContainer.new()
	_end_box.add_theme_constant_override("separation", 10)
	_end_box.visible = false
	holder.add_child(_end_box)

	_continue_button = Button.new()
	_style_button(_continue_button, "continuar", 112)
	_continue_button.pressed.connect(_on_continue)
	_end_box.add_child(_continue_button)

	_quit_button = Button.new()
	_style_button(_quit_button, "salir", 112)
	_quit_button.visible = false
	_quit_button.pressed.connect(_on_quit)
	_end_box.add_child(_quit_button)


func _load_font() -> void:
	_font = load(FONT_PATH)
	if _font:   # sin suavizado: letras bien cuadradas
		_font.antialiasing = TextServer.FONT_ANTIALIASING_NONE
		_font.hinting = TextServer.HINTING_NONE
		_font.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED


## Texto con la fuente pixelada y borde negro (se lee sobre cualquier fondo).
func _style_text(label: Label, font_size: int, color: Color = Color.WHITE) -> void:
	if _font:
		label.add_theme_font_override("font", _font)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(0.07, 0.03, 0.05))
	label.add_theme_constant_override("outline_size", maxi(4, font_size / 4))


func _make_panel(parent: Node, min_width: float, margin: float = 8.0) -> PanelContainer:
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.05, 0.09, 0.88)
	style.border_color = Color(0.62, 0.45, 0.28)
	style.set_border_width_all(2)
	style.set_corner_radius_all(6)
	style.set_content_margin_all(margin)
	panel.add_theme_stylebox_override("panel", style)
	panel.custom_minimum_size = Vector2(min_width, 0)
	parent.add_child(panel)
	return panel


func _make_label(parent: Node, font_size: int) -> Label:
	var label := Label.new()
	_style_text(label, font_size)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)
	return label


## Barrita pequeña con el nombre.
func _make_name_tag(parent: Node, text: String) -> void:
	var tag := _make_panel(parent, 0, 5.0)
	tag.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var label := _make_label(tag, 20)
	label.autowrap_mode = TextServer.AUTOWRAP_OFF   # una sola línea, en horizontal
	label.text = text


func _make_bar(parent: Node, max_value: int) -> PixelHealthBar:
	var bar := PixelHealthBar.new(4)
	bar.setup(max_value)
	parent.add_child(bar)
	return bar


## Botón con imagen pixelada (assets/sprites/ui/btn_<nombre>_<estado>.png). El texto va dentro de la imagen.
func _style_button(button: Button, btn_name: String, art_width: int) -> void:
	button.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	button.text = ""
	button.custom_minimum_size = Vector2(art_width * 3.0, 72.0)
	var states := {"normal": "normal", "hover": "hover", "pressed": "pressed",
			"hover_pressed": "pressed", "disabled": "disabled"}
	for state: String in states:
		var style := StyleBoxTexture.new()
		style.texture = load(SPRITES + "ui/btn_%s_%s.png" % [btn_name, states[state]])
		button.add_theme_stylebox_override(state, style)
	var focus := StyleBoxFlat.new()   # marco blanco = el "cursor" del teclado
	focus.draw_center = false
	focus.border_color = Color.WHITE
	focus.set_border_width_all(3)
	focus.set_corner_radius_all(6)
	button.add_theme_stylebox_override("focus", focus)


func _make_shadow() -> Polygon2D:
	var shadow := Polygon2D.new()
	var points := PackedVector2Array()
	for i in 24:
		var a := TAU * i / 24.0
		points.append(Vector2(cos(a), sin(a)))
	shadow.polygon = points
	shadow.color = Color(0, 0, 0, 0.4)
	_stage.add_child(shadow)
	return shadow


## Coloca todo según el tamaño de la ventana.
func _layout() -> void:
	var vp := get_viewport().get_visible_rect().size
	_unit = maxf(3.0, roundf(vp.y / 130.0))
	var ground_y := vp.y * 0.58
	_player_home = Vector2(vp.x * 0.24, ground_y)
	_enemy_home = Vector2(vp.x * 0.76, ground_y)

	_player.scale = Vector2.ONE * _unit
	_enemy.scale = _enemy_scale()
	_player_shadow.scale = Vector2(11.0, 3.0) * _unit
	_enemy_shadow.scale = Vector2(11.0, 3.0) * _unit * (_enemy_data.frame_size.x * _enemy_data.sprite_scale / 32.0)
	if not _busy:
		_player.position = _player_home
		_enemy.position = _enemy_home


# ================================================================ Tamaño del enemigo (varía: diablitos 32 px, jefe 64 px)

func _enemy_scale() -> Vector2:
	return Vector2.ONE * _unit * _enemy_data.sprite_scale


## Centro del cuerpo del enemigo respecto a sus pies, en píxeles de pantalla.
func _enemy_body_offset() -> Vector2:
	return Vector2(0.0, -0.45 * _enemy_data.frame_size.y * _enemy_data.sprite_scale * _unit)


## Distancia entre el centro del jugador y el del enemigo cuando se golpean (cuerpo a cuerpo).
func _enemy_reach() -> float:
	return (10.0 + 0.5 * _enemy_data.frame_size.x * _enemy_data.sprite_scale) * _unit


func _cells_or(cells: Array[Vector2i], fallback: Vector2i) -> Array[Vector2i]:
	if not cells.is_empty():
		return cells
	var result: Array[Vector2i] = [fallback]
	return result


# ================================================================ Animación: utilidades

func _row_cells(row: int) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for col in 4:
		cells.append(Vector2i(col, row))
	return cells


func _add_anim(frames: SpriteFrames, anim: String, tex: Texture2D, cells: Array[Vector2i],
		frame_size: Vector2, fps: float, loop: bool) -> void:
	if frames.has_animation("default"):
		frames.remove_animation("default")
	frames.add_animation(anim)
	frames.set_animation_speed(anim, fps)
	frames.set_animation_loop(anim, loop)
	for cell: Vector2i in cells:
		var atlas := AtlasTexture.new()
		atlas.atlas = tex
		atlas.region = Rect2(Vector2(cell) * frame_size, frame_size)
		frames.add_frame(anim, atlas)


## Sprite animado a partir de una hoja horizontal de fx/ (animación "a").
func _make_anim_sprite(file: String, frame_size: Vector2, count: int, fps: float, loop: bool) -> AnimatedSprite2D:
	var tex: Texture2D = load(SPRITES + file)
	var cells: Array[Vector2i] = []
	for i in count:
		cells.append(Vector2i(i, 0))
	var frames := SpriteFrames.new()
	_add_anim(frames, "a", tex, cells, frame_size, fps, loop)
	var sprite := AnimatedSprite2D.new()
	sprite.sprite_frames = frames
	sprite.play("a")
	return sprite


## Efecto de una sola vez (golpe, salpicadura...) que se borra solo al terminar.
func _spawn_fx(file: String, frame_size: Vector2, count: int, pos: Vector2, size_mult: float = 1.0, fps: float = 14.0) -> void:
	var fx := _make_anim_sprite(file, frame_size, count, fps, false)
	fx.position = pos
	fx.scale = Vector2.ONE * _unit * size_mult
	fx.z_index = 5
	_stage.add_child(fx)
	fx.animation_finished.connect(fx.queue_free)


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _move(node: Node2D, to: Vector2, seconds: float, ease_type: Tween.EaseType = Tween.EASE_OUT) -> void:
	var tween := create_tween()
	tween.set_trans(Tween.TRANS_QUAD).set_ease(ease_type)
	tween.tween_property(node, "position", to, seconds)
	await tween.finished


## Empujoncito horizontal y vuelta (retroceso al disparar o al recibir un golpe).
func _nudge(node: Node2D, dx: float, seconds: float = 0.07) -> void:
	var origin_x := node.position.x
	var tween := create_tween()
	tween.tween_property(node, "position:x", origin_x + dx, seconds)
	tween.tween_property(node, "position:x", origin_x, seconds * 2.0)
	await tween.finished


func _shake(strength: float) -> void:
	var tween := create_tween()
	for i in 4:
		tween.tween_property(_stage, "position", Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * strength, 0.04)
	tween.tween_property(_stage, "position", Vector2.ZERO, 0.04)


## Color "normal" de un personaje: el enemigo brilla rojo si está cargando; el jugador se ve morado con miedo.
func _base_color(sprite: AnimatedSprite2D) -> Color:
	if sprite == _enemy:
		return (Color(1.5, 0.7, 0.7) if _is_charged() else Color.WHITE) * _enemy_data.tint
	return Color(0.75, 0.6, 1.0) if _manager.player_fear_turns > 0 else Color.WHITE


func _is_charged() -> bool:
	return String(_manager.intent.get("id", "")) == "embestida"


func _flash(sprite: AnimatedSprite2D, color: Color) -> void:
	sprite.modulate = color
	create_tween().tween_property(sprite, "modulate", _base_color(sprite), 0.3)


func _float_number(sprite: Node2D, amount: int) -> void:
	var label := Label.new()
	label.text = "-%d" % amount
	_style_text(label, 40, Color(1.0, 0.9, 0.3))
	label.add_theme_constant_override("outline_size", 10)
	add_child(label)
	var now := Time.get_ticks_msec()
	_num_stack = _num_stack + 1 if now - _last_num_msec < 150 else 0
	_last_num_msec = now
	var lift := 30.0 * _unit
	if sprite == _enemy:
		lift = 0.9 * _enemy_data.frame_size.y * _enemy_data.sprite_scale * _unit
	label.global_position = sprite.global_position + Vector2(-20.0, -lift - _num_stack * 44.0)
	var tween := create_tween().set_parallel(true)
	tween.tween_property(label, "position:y", label.position.y - 50.0, 0.8)
	tween.tween_property(label, "modulate:a", 0.0, 0.8).set_delay(0.3)
	tween.chain().tween_callback(label.queue_free)


## Pose en reposo de ambos: depende de la intención del enemigo y de los estados.
func _apply_idle_pose() -> void:
	if _busy or _manager.state == TurnCombat.State.ENDED:
		return
	var anim := "windup" if _is_charged() else "idle"
	if _enemy.animation != StringName(anim):
		_enemy.play(anim)
	_enemy.modulate = _base_color(_enemy)
	_player.modulate = _base_color(_player)
	_shield.visible = _manager.player_guarding
	_enemy_flame.visible = _manager.enemy_burn_turns > 0


# ================================================================ Refresco de la interfaz

func _refresh() -> void:
	_enemy_bar.set_target(_manager.enemy_hp)
	var enemy_text := "PV %d/%d" % [_manager.enemy_hp, _enemy_data.max_hp]
	if _enemy_data.color_name != "":
		enemy_text += "   [Color: %s]" % _enemy_data.color_name
	if _manager.enemy_burn_turns > 0:
		enemy_text += "   [Quemado: %d]" % _manager.enemy_burn_turns
	_enemy_status.text = enemy_text
	if _manager.state == TurnCombat.State.ENDED:
		_intent_label.text = ""
	else:
		_intent_label.text = "Intención: " + String(_manager.intent["text"])

	var hint_index: int = _manager.turn - 1
	_hint_label.text = _hints[hint_index] if _manager.state == TurnCombat.State.PLAYER_TURN and hint_index < _hints.size() else ""

	_player_bar.set_target(PlayerStats.hp)
	var player_text := "PV %d/%d" % [PlayerStats.hp, PlayerStats.max_hp]
	if _manager.player_fear_turns > 0:
		player_text += "   [Miedo: %d]" % _manager.player_fear_turns
	if _manager.player_guarding:
		player_text += "   [Guardia]"
	_player_status.text = player_text

	for id: String in TurnCombat.ACTION_ORDER:
		var button: Button = _buttons[id]
		button.visible = _manager.is_unlocked(id)
		var blocked := _busy and not (_flask_window_open and id == "agua_bendita")
		button.disabled = blocked or not _manager.can_use(id)

	_apply_idle_pose()


func _focus_first_action() -> void:
	for id: String in TurnCombat.ACTION_ORDER:
		var button: Button = _buttons[id]
		if button.visible and not button.disabled:
			button.grab_focus()
			return


# ================================================================ Turno del jugador

func _on_action_pressed(id: String) -> void:
	# Otra pulsación del agua bendita mientras vuela el primer frasco = ataque doble
	if _flask_window_open and id == "agua_bendita":
		_double_requested = true
		return
	if _busy or not _manager.can_use(id):
		return
	if id == "agua_bendita" and _manager.can_double(id):
		_flask_window_open = true   # mantiene el botón activo ese instante
	_run_action(id)


func _run_action(id: String) -> void:
	_busy = true
	_refresh()

	match id:
		"golpe":
			await _player_melee(id)
		"cerbatana":
			await _player_shoot(id, "fx/dart.png", 1)
		"dardo_fuego":
			await _player_shoot(id, "fx/dart_fire.png", 2)
		"agua_bendita":
			await _player_throw_flask(id)
		"defender":
			await _player_guard(id)
		"huir":
			await _player_flee(id)

	# Si el combate sigue, responde el enemigo.
	if _manager.state == TurnCombat.State.ENEMY_TURN:
		await _wait(0.5)
		await _enemy_turn_animated()

	if _manager.state != TurnCombat.State.ENDED:
		_busy = false
		_refresh()
		_focus_first_action()


## Golpe: el jugador corre hasta el enemigo, le pega y vuelve.
func _player_melee(id: String) -> void:
	_player.play("run_right")
	await _move(_player, _enemy_home + Vector2(-_enemy_reach(), 0.0), 0.32, Tween.EASE_IN)
	AudioManager.play_sfx("golpe")
	_spawn_fx("fx/impact.png", Vector2(32, 32), 4, _enemy_home + Vector2(-0.3 * _enemy_reach(), 0.0) + _enemy_body_offset(), 1.6)
	_manager.perform_player_action(id)
	await _wait(0.28)
	_player.play("run_left")
	await _move(_player, _player_home, 0.3)
	_player.play("idle")


## Cerbatana / dardo de fuego: retrocede al soplar y el dardo vuela hasta el enemigo.
func _player_shoot(id: String, dart_file: String, frames: int) -> void:
	_player.play("idle")
	_nudge(_player, -4.0 * _unit)  # retroceso (sin esperar)
	AudioManager.play_sfx(id)  # "cerbatana" o "dardo_fuego"
	var dart := _make_anim_sprite(dart_file, Vector2(16, 10), frames, 12.0, true)
	dart.scale = Vector2.ONE * _unit
	dart.z_index = 6
	dart.position = _player_home + Vector2(12.0 * _unit, -17.0 * _unit)
	_stage.add_child(dart)
	await _move(dart, _enemy_home + Vector2(-0.25 * _enemy_reach(), 0.0) + _enemy_body_offset(), 0.35, Tween.EASE_IN)
	dart.queue_free()
	_spawn_fx("fx/impact.png", Vector2(32, 32), 4, _enemy_home + Vector2(-0.25 * _enemy_reach(), 0.0) + _enemy_body_offset(), 1.4)
	_manager.perform_player_action(id)
	await _wait(0.4)


## Agua bendita: 1 pulsación = el frasco sale AL INSTANTE y hace un solo ataque.
## Si pulsas otra vez mientras vuela el primer frasco, sale un segundo y el ataque es doble.
func _player_throw_flask(id: String) -> void:
	_double_requested = false
	_throw_one_flask(_enemy_home + _enemy_body_offset())   # sale ya

	var elapsed := 0.0
	while _flask_window_open and elapsed < DOUBLE_WINDOW and not _double_requested:
		await _wait(0.03)
		elapsed += 0.03
	_flask_window_open = false
	_refresh()

	var times := 1
	if _double_requested and _manager.can_double(id):
		times = 2
		await _throw_one_flask(_enemy_home + _enemy_body_offset() + Vector2(2.0 * _unit, -4.0 * _unit))
	else:
		await _wait(maxf(0.0, FLASK_TIME - elapsed) + 0.03)   # espera a que aterrice el primero
	_double_requested = false

	_manager.perform_player_action(id, times)
	_flash(_enemy, Color(0.6, 0.9, 2.2))
	await _wait(0.5)


func _throw_one_flask(end: Vector2) -> void:
	var flask := _make_anim_sprite("fx/flask.png", Vector2(14, 16), 1, 1.0, true)
	flask.scale = Vector2.ONE * _unit
	flask.z_index = 6
	_stage.add_child(flask)
	AudioManager.play_sfx("lanzar")
	var start := _player_home + Vector2(10.0 * _unit, -20.0 * _unit)
	var tween := create_tween()
	tween.tween_method(_flask_step.bind(flask, start, end), 0.0, 1.0, FLASK_TIME)
	await tween.finished
	flask.queue_free()
	_spawn_fx("fx/holy_splash.png", Vector2(32, 32), 4, end, 2.6, 10.0)
	AudioManager.play_sfx("agua_bendita")


func _flask_step(t: float, flask: Node2D, start: Vector2, end: Vector2) -> void:
	flask.position = start.lerp(end, t) + Vector2(0.0, -sin(t * PI) * 22.0 * _unit)
	flask.rotation = t * TAU * 2.0


## Guardia: aparece una burbuja protectora que dura hasta que el enemigo golpea.
func _player_guard(id: String) -> void:
	_manager.perform_player_action(id)
	AudioManager.play_sfx("defender")
	_shield.visible = true
	_shield.scale = Vector2(0.2, 0.2)
	var tween := create_tween()
	tween.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(_shield, "scale", Vector2(0.9, 0.9), 0.3)
	await tween.finished
	await _wait(0.2)


## Huir: si sale bien corre fuera de la pantalla; si no, tropieza.
func _player_flee(id: String) -> void:
	_manager.perform_player_action(id)
	AudioManager.play_sfx("huir" if _manager.state == TurnCombat.State.ENDED else "huir_falla")
	if _manager.state == TurnCombat.State.ENDED:
		_player.play("run_left")
		await _move(_player, Vector2(-40.0 * _unit, _player_home.y), 0.7, Tween.EASE_IN)
	else:
		_player.play("run_left")
		await _nudge(_player, -8.0 * _unit, 0.12)
		_player.play("idle")
		await _wait(0.2)


# ================================================================ Turno del enemigo

func _enemy_turn_animated() -> void:
	var intent_id: String = _manager.intent["id"]

	# Fase 1: la quemadura (si lo mata, _on_finished se encarga del final)
	var was_burning := _manager.enemy_burn_turns > 0
	if was_burning: AudioManager.play_sfx("quemadura")
	if not _manager.enemy_burn_phase():
		return
	if was_burning:
		await _wait(0.7)

	# Fase 2: la acción anunciada
	match intent_id:
		"ataque":
			await _enemy_lunge(false)
		"embestida":
			await _enemy_lunge(true)
		"susto":
			await _enemy_scare()
		"cargar":
			await _enemy_charge()


## Zarpazo / embestida: se prepara, corre hacia el jugador, pega y vuelve.
func _enemy_lunge(heavy: bool) -> void:
	_enemy.modulate = Color.WHITE
	_enemy.play("windup")
	await _wait(0.2 if heavy else 0.35)
	_enemy.play("strike")
	AudioManager.play_sfx("zarpazo", 0.08, 2.0 if heavy else 0.0)
	await _move(_enemy, _player_home + Vector2(_enemy_reach(), 0.0), 0.16 if heavy else 0.24, Tween.EASE_IN)
	_spawn_fx("fx/impact.png", Vector2(32, 32), 4, _player_home + Vector2(6.0 * _unit, -14.0 * _unit), 2.2 if heavy else 1.6)
	_manager.enemy_action_phase()   # aplica el daño (y la guardia, si la hay)
	_shield.visible = false
	await _wait(0.3)
	_enemy.play("idle")
	await _move(_enemy, _enemy_home, 0.3)


## Susto: se agranda, lanza ondas moradas al jugador y le mete miedo.
func _enemy_scare() -> void:
	_enemy.play("windup")
	var tween := create_tween()
	tween.tween_property(_enemy, "scale", _enemy_scale() * 1.3, 0.15)
	tween.tween_property(_enemy, "scale", _enemy_scale(), 0.25)
	AudioManager.play_sfx("susto")
	_spawn_fx("fx/scare.png", Vector2(48, 48), 4, _player_home + Vector2(0.0, -14.0 * _unit), 2.4, 8.0)
	await _wait(0.35)
	_manager.enemy_action_phase()
	await _wait(0.6)


## Cargar: se agacha y se pone rojo; el siguiente turno embiste.
func _enemy_charge() -> void:
	_enemy.play("windup")
	var tween := create_tween()
	tween.tween_property(_enemy, "scale", _enemy_scale() * Vector2(1.15, 0.85), 0.2)
	tween.tween_property(_enemy, "scale", _enemy_scale(), 0.2)
	_enemy.modulate = Color(1.6, 0.6, 0.6)
	AudioManager.play_sfx("carga")
	await _wait(0.5)
	_manager.enemy_action_phase()
	await _wait(0.3)


# ================================================================ Eventos del combate

func _on_state_changed(_new_state: int) -> void:
	_refresh()


func _on_hit(target: String, amount: int) -> void:
	var sprite: AnimatedSprite2D = _enemy if target == "enemy" else _player
	AudioManager.combat_hit(target, amount >= _enemy_data.charge_min, _manager.player_guarding)
	_flash(sprite, Color(1.0, 0.3, 0.3))
	_float_number(sprite, amount)
	_shake(_unit * (1.0 + amount / 6.0))
	if target == "enemy":
		_enemy.play("hurt")
		get_tree().create_timer(0.35).timeout.connect(_restore_enemy_pose)
		_nudge(_enemy, 4.0 * _unit)
	else:
		_nudge(_player, -4.0 * _unit)


func _restore_enemy_pose() -> void:
	if _manager.state == TurnCombat.State.ENDED:
		return
	if _enemy.animation == &"hurt":
		_enemy.play("windup" if _is_charged() else "idle")


func _on_finished(result: int) -> void:
	_result = result
	AudioManager.combat_result(result)
	_busy = true
	_refresh()
	match result:
		TurnCombat.Result.VICTORY:
			await _enemy_death()
		TurnCombat.Result.DEFEAT:
			await _player_down()
		_:
			await _wait(0.8)

	_actions_box.hide()
	_end_box.show()
	if result == TurnCombat.Result.DEFEAT:
		_style_button(_continue_button, "rejugar", 112)
		_quit_button.show()
	_continue_button.grab_focus()


## El diablito recibe el golpe final: estallan chispas y se desvanece.
func _enemy_death() -> void:
	_enemy_flame.visible = false
	_enemy.modulate = Color.WHITE
	if _enemy.sprite_frames.has_animation("death"):
		_enemy.play("death")   # animación de muerte del propio enemigo
		_spawn_fx("fx/impact.png", Vector2(32, 32), 4, _enemy_home + _enemy_body_offset(), 1.6)
		await _enemy.animation_finished
		await _wait(0.15)
		var fade := create_tween()
		fade.tween_property(_enemy, "modulate:a", 0.0, 0.3)
		await fade.finished
		return
	_enemy.play("hurt")
	for i in 3:
		var spread := _enemy_data.sprite_scale * _unit
		var pos := _enemy_home + Vector2(randf_range(-10.0, 10.0) * spread, randf_range(-0.8, -0.2) * _enemy_data.frame_size.y * spread)
		_spawn_fx("fx/impact.png", Vector2(32, 32), 4, pos, 1.4)
		await _wait(0.18)
	var tween := create_tween().set_parallel(true)
	tween.tween_property(_enemy, "modulate:a", 0.0, 0.5)
	tween.tween_property(_enemy, "scale", _enemy_scale() * 1.3, 0.5)
	await tween.finished


## El jugador cae derrotado.
func _player_down() -> void:
	_shield.visible = false
	var tween := create_tween().set_parallel(true)
	tween.tween_property(_player, "rotation", -1.5, 0.5)
	tween.tween_property(_player, "modulate", Color(0.55, 0.55, 0.55), 0.5)
	await tween.finished
	await _wait(0.4)


func _on_continue() -> void:
	finished.emit(_result)
	queue_free()


func _on_quit() -> void:
	finished.emit(TurnCombat.Result.RETREAT)
	queue_free()
