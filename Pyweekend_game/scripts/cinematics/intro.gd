## CINEMÁTICA DE INTRO (Nueva partida). Se cuenta DESDE DENTRO del mundo: el alma de
## Cantuña llama a su hijo (el jugador) y el diablo mayor se burla de él.
## Historia del "Concepto de Lore 1" (pág. 1).
##
## Se instancia en scenes/nivel1_entrada.tscn (nodo "Intro"). Al cargar el Nivel 1:
##   - Partida NUEVA (no existe user://partida.json y no está la bandera "intro_vista"):
##     tapa la sala, pausa el juego y desactiva los controles del jugador.
##   - Hay partida guardada (continuar): se borra sola sin mostrar nada.
##
## Controles: cualquier tecla / clic = completa la frase o pasa a la siguiente.
##            Esc = salta toda la intro. Sin tocar nada avanza sola (~35 s).
## Al final la cámara se aleja hasta el tamaño y el lugar del jugador real y la
## oscuridad se desvanece: la sala empieza desde ese mismo punto.
## Entonces guarda "intro_vista", despausa, devuelve el control, emite "finished"
## y se libera (queue_free).
##
## Ligera y apta para Web: sprites que ya existen, Tweens, sin vídeo, shaders ni hilos.
## Para verla otra vez: borra user://partida.json, o abre esta escena sola (F6).
extends CanvasLayer

## Se emite al terminar la cinemática o al saltarla.
signal finished
## Gancho para música/sonido: empieza la frase "index". speaker = "padre" o "diablo".
signal line_started(index: int, speaker: String)
## Gancho para música/sonido: empieza el final (la cámara se aleja hacia el jugador).
signal outro_started

const FLAG := "intro_vista"  ## Bandera de GameState: la intro ya se vio
const MUSIC_INTRO := "intro"     ## Pista de AudioManager durante la intro
const MUSIC_AFTER := "explorar"  ## Pista al terminar o saltar
const DEVIL_ENTRANCE_LINE := 2   ## Frase en la que aparece el diablo mayor (efecto "susto")
const PAL := preload("res://scripts/cinematics/cinematic_palette.gd")
const FINAL := preload("res://scripts/cinematics/final.gd")  ## Guardados de después del final

const FONT := preload("res://assets/fonts/pixelcraft.ttf")
const TEX_CHURCH := preload("res://assets/sprites/env/battle_bg.png")
const TEX_HERO_IDLE := preload("res://assets/sprites/player/IDLE PONCHO1.png")
const TEX_BOSS := preload("res://assets/sprites/enemys/Jefe.png")
const TEX_RED := preload("res://assets/sprites/enemys/DiablitoRojo.png")
const TEX_BLUE := preload("res://assets/sprites/enemys/DiablitoAzul.png")
const TEX_GREEN := preload("res://assets/sprites/enemys/DiablitoVerde.png")
const TEX_FLAME := preload("res://assets/sprites/fx/flame.png")

const PADRE := "padre"
const DIABLO := "diablo"
## Guion: quién habla, qué dice y cuánto se queda la frase completa (pausas variadas:
## más largas tras las frases emotivas). La pantalla no admite Á É Í Ó Ú Ñ mayúsculas.
const LINES: Array[Dictionary] = [
	{"who": PADRE, "text": "Hijo... ¿me escuchas?", "hold": 1.4},
	{"who": PADRE, "text": "Sigo aquí... atrapado entre estas piedras.", "hold": 1.9},
	{"who": DIABLO, "text": "Je, je... tú mismo lo encerraste, muchacho.", "hold": 1.2},
	{"who": DIABLO, "text": "Pusiste el último ladrillo para ser inmortal. ¿Ya te olvidaste?", "hold": 1.6},
	{"who": PADRE, "text": "Ese ladrillo me encierra... y abrió el paso a los demonios.", "hold": 1.9},
	{"who": DIABLO, "text": "Esta iglesia ya es nuestra. Después, todo el Ecuador.", "hold": 1.4},
	{"who": PADRE, "text": "Llevas mi poncho, hijo. Que te abrigue... y te proteja.", "hold": 2.0},
	{"who": PADRE, "text": "Levántate. Quita el último ladrillo... y libérame.", "hold": 2.2},
]
const HINT_TEXT := "Esc: saltar     tecla o clic: seguir"

const CHARS_PER_SECOND := 30.0  # Ritmo de la máquina de escribir
const PAUSE_COMMA := 0.2       # Respiros dentro de la frase
const PAUSE_STOP := 0.35
const PAUSE_DOTS := 0.5         # "..."
const TEXT_WIDTH := 560.0
const TEXT_HEIGHT := 84.0
const PLAYER_ZOOM := 2.0  # Zoom de la Camera2D del jugador (PONCHO.tscn)
const HERO_SCALE := 4.0   # Escala del hijo en la intro (al final: HERO_SCALE * cam = PLAYER_ZOOM)
## Desde dónde "habla" cada uno (coordenadas del escenario).
const ANCHOR_FATHER := Vector2(0, -210)  # Sobre el alma, en el muro
const ANCHOR_DEVIL := Vector2(220, -120) # Sobre la cabeza del diablo mayor

## Mostrarla aunque haya partida guardada (solo para pruebas).
@export var always_play: bool = false

enum State { OPENING, TYPING, HOLDING, OUTRO, DONE }
var _state := State.OPENING
var _standalone := false
var _paused_by_me := false
var _player: Player = null
var _line := -1

var _main: Tween = null    # Apertura / final
var _typing: Tween = null  # Máquina de escribir de la frase actual
var _beat: Tween = null    # Lo que pasa en escena con cada frase
var _jitter: Tween = null  # Temblor del texto del diablo
var _drift: Tween = null   # Cámara que respira
var _hold: Timer = null    # Espera antes de pasar sola a la siguiente frase

var _root: Control
var _stage: Control
var _cam: Node2D
var _church: Sprite2D
var _torches: Array[AnimatedSprite2D] = []
var _brick: ColorRect
var _soul: AnimatedSprite2D
var _hero: AnimatedSprite2D
var _boss: AnimatedSprite2D
var _devils: Array[AnimatedSprite2D] = []
var _flames: Array[AnimatedSprite2D] = []
var _text: Label
var _text_base := Vector2.ZERO
var _flash: ColorRect
var _fade: ColorRect


func _ready() -> void:
	layer = 10  # Encima del HUD (1), del combate (2) y del tutorial (3)
	process_mode = Node.PROCESS_MODE_ALWAYS  # Sigue funcionando con el juego en pausa
	_standalone = get_parent() == get_tree().root  # Abierta sola con F6
	if not _should_play():
		queue_free()
		return
	_build()  # Ya en el primer fotograma tapa la sala
	_hold = Timer.new()
	_hold.one_shot = true
	_hold.timeout.connect(_next_line)
	add_child(_hold)
	get_tree().paused = true  # Nada de la sala avanza: pistas, tutorial, diablitos...
	_paused_by_me = true
	_grab_player.call_deferred()
	_start_ambience()
	_open()
	# Música de la intro (AudioManager es estático y su nodo sigue con el juego en pausa).
	# En la Web el navegador la deja sonar tras la primera tecla/clic, que aquí solo avanza
	# la frase: la intro no se salta y la música se oye.
	AudioManager.play_music(MUSIC_INTRO, 1.5)


func _exit_tree() -> void:
	if _paused_by_me:  # Por si la sala cambia a mitad de la intro
		get_tree().paused = false


func _should_play() -> bool:
	if always_play or _standalone:
		return true
	if FINAL.handle_save_after_ending():  # Guardado de después del final: nueva partida o ver el final
		return false
	return not GameState.has_save() and not GameState.has_flag(FLAG)


func _grab_player() -> void:
	if _state == State.DONE or _standalone or not is_inside_tree():
		return
	_player = WorldObject.find_player(self)
	if _player != null:
		_player.controls_enabled = false


# ---------------------------------------------------------------------------
# ENTRADA DEL JUGADOR: seguir (cualquier tecla / clic) o saltar (Esc)
# ---------------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	if _state == State.DONE:
		return
	if not (event is InputEventMouseMotion):
		get_viewport().set_input_as_handled()  # Nada llega a la sala durante la intro
	var key := event as InputEventKey
	var mouse := event as InputEventMouseButton
	if key != null and key.pressed and not key.echo:
		if key.keycode == KEY_ESCAPE:
			_finish(0.4)
		else:
			_advance()
	elif mouse != null and mouse.pressed:
		_advance()


## Primera pulsación: termina de escribir la frase. Segunda: pasa a la siguiente.
func advance() -> void:
	_advance()


func _advance() -> void:
	match _state:
		State.OPENING:
			_kill(_main)
			_fade.color.a = 0.0
			_next_line()
		State.TYPING:
			_kill(_typing)
			_text.visible_characters = -1
			_on_typed()
		State.HOLDING:
			_hold.stop()
			_next_line()


func _finish(fade_time: float) -> void:
	if _state == State.DONE:
		return
	_state = State.DONE
	for tween: Tween in [_main, _typing, _beat, _jitter, _drift]:
		_kill(tween)
	_hold.stop()
	if _paused_by_me:
		get_tree().paused = false
		_paused_by_me = false
	if not _standalone:
		GameState.set_flag(FLAG)  # Guarda: no se repite al cargar la partida
	if is_instance_valid(_player):
		_player.controls_enabled = true
	AudioManager.play_music(MUSIC_AFTER, 2.0)  # Fundido cruzado a la exploración
	finished.emit()
	if fade_time <= 0.0:
		queue_free()
		return
	var out := create_tween()
	out.tween_property(_root, "modulate:a", 0.0, fade_time)
	out.tween_callback(queue_free)


func _kill(tween: Tween) -> void:
	if tween != null and tween.is_valid():
		tween.kill()


## Lleva un Tween de escena a su estado final al instante (si el jugador adelanta).
func _complete(tween: Tween) -> void:
	if tween != null and tween.is_valid() and tween.is_running():
		tween.custom_step(60.0)
	_kill(tween)


# ---------------------------------------------------------------------------
# FLUJO: apertura -> frases -> final
# ---------------------------------------------------------------------------

func _open() -> void:
	_state = State.OPENING
	_main = create_tween()
	_main.tween_interval(0.3)
	_main.tween_property(_fade, "color:a", 0.0, 1.4).set_trans(Tween.TRANS_SINE)
	_main.tween_callback(_next_line)


func _next_line() -> void:
	if _state == State.DONE or _state == State.OUTRO:
		return
	_line += 1
	if _line >= LINES.size():
		_outro()
		return
	var data: Dictionary = LINES[_line]
	var who: String = data["who"]
	_kill(_jitter)
	_text.text = data["text"]
	_text.visible_characters = 0
	_text.add_theme_color_override("font_color", PAL.VOICE_FATHER if who == PADRE else PAL.VOICE_DEVIL)
	_place_text(ANCHOR_FATHER if who == PADRE else ANCHOR_DEVIL)
	if who == DIABLO:
		_shake_text()
		_red_pulse()
	_play_beat(_line)
	if _line == DEVIL_ENTRANCE_LINE:
		AudioManager.play_sfx("susto", 0.05, -6.0)  # Aparece el diablo mayor
	line_started.emit(_line, who)
	_type(data["text"])


## Máquina de escribir con respiros en las comas, puntos y "...".
func _type(line: String) -> void:
	_state = State.TYPING
	_typing = create_tween()
	var shown := 0
	var i := 0
	while i < line.length():
		var pause := 0.0
		var c := line[i]
		if line.substr(i, 3) == "...":
			i += 2
			pause = PAUSE_DOTS
		elif c == ",":
			pause = PAUSE_COMMA
		elif c in [".", "?", "!", ":"]:
			pause = PAUSE_STOP
		i += 1
		if pause > 0.0 or i >= line.length():
			_typing.tween_property(_text, "visible_characters", i, (i - shown) / CHARS_PER_SECOND).from(shown)
			shown = i
			if pause > 0.0 and i < line.length():
				_typing.tween_interval(pause)
	_typing.tween_callback(_on_typed)


func _on_typed() -> void:
	if _state != State.TYPING:
		return
	_state = State.HOLDING
	_hold.start(float(LINES[_line]["hold"]))


## Final: la oscuridad se cierra sobre todo menos el hijo, la cámara se aleja hasta el
## tamaño y el sitio del jugador real, y la intro se desvanece sobre la sala.
func _outro() -> void:
	_state = State.OUTRO
	_complete(_beat)
	_kill(_drift)
	outro_started.emit()
	var target := _hero_target()
	_main = create_tween()
	_main.tween_property(_text, "modulate:a", 0.0, 0.5)
	for node: CanvasItem in [_church, _brick, _soul, _boss] + _torches + _devils + _flames:
		_main.parallel().tween_property(node, "modulate:a", 0.0, 1.0)
	_main.tween_callback(_look.bind(&"idle_down"))  # Te mira: ahora juegas tú
	_main.tween_property(_cam, "scale", Vector2.ONE * (PLAYER_ZOOM / HERO_SCALE), 1.4).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_main.parallel().tween_property(_cam, "position", Vector2.ZERO, 1.4).set_trans(Tween.TRANS_SINE)
	_main.parallel().tween_property(_hero, "position", target, 1.4).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_main.tween_interval(0.3)
	_main.tween_property(_root, "modulate:a", 0.0, 1.0)
	_main.tween_callback(_finish.bind(0.0))


## Posición (en el escenario, con la cámara ya alejada) donde está el sprite del jugador.
func _hero_target() -> Vector2:
	var screen := _stage.global_position
	if is_instance_valid(_player):
		var sprite := _player.get_node_or_null("AnimatedSprite2D") as Node2D
		var node: Node2D = sprite if sprite != null else _player
		screen = node.get_global_transform_with_canvas().origin
	return (screen - _stage.global_position) / (PLAYER_ZOOM / HERO_SCALE)


# ---------------------------------------------------------------------------
# ESCENAS DE CADA FRASE
# ---------------------------------------------------------------------------

func _play_beat(index: int) -> void:
	_complete(_beat)  # Si el jugador adelantó, la frase anterior termina de golpe
	var b := create_tween()
	_beat = b
	match index:
		0:  # Una luz en el muro. El hijo, en la penumbra, busca de dónde viene la voz.
			b.tween_property(_soul, "modulate:a", 1.0, 1.2)
			b.parallel().tween_property(_brick, "modulate:a", 1.0, 1.2)
			b.tween_callback(_look.bind(&"idle_left"))
			b.tween_interval(0.8)
			b.tween_callback(_look.bind(&"idle_right"))
			b.tween_interval(0.8)
			b.tween_callback(_look.bind(&"idle_down"))
		1:  # La encuentra: mira hacia arriba, al ladrillo.
			b.tween_callback(_look.bind(&"idle_up"))
			b.tween_property(_brick, "modulate", Color(PAL.FLAME_LIGHT, 1.0), 1.2)
			b.parallel().tween_property(_hero, "modulate", PAL.CHURCH_DIM, 1.2)
		2:  # El diablo mayor sale de la oscuridad (gris) y enrojece.
			b.tween_callback(_look.bind(&"idle_right"))
			b.tween_property(_boss, "modulate:a", 1.0, 0.8)
			b.parallel().tween_property(_soul, "modulate:a", 0.45, 0.8)
			b.tween_property(_boss, "modulate", Color(PAL.DEVIL_RED, 1.0), 1.0)
		3:  # Se acerca; el ladrillo arde en rojo.
			b.tween_property(_boss, "position:x", _boss.position.x - 30.0, 2.0).set_trans(Tween.TRANS_SINE)
			b.parallel().tween_property(_brick, "modulate", Color(PAL.DEVIL_RED, 1.0), 0.6)
		4:  # El padre vuelve a brillar; los diablitos suben del suelo.
			b.tween_property(_soul, "modulate:a", 1.0, 0.6)
			b.parallel().tween_property(_church, "modulate", PAL.CHURCH_DIM.lerp(PAL.DEVIL_RED, 0.25), 1.5)
			b.parallel().tween_callback(_look.bind(&"idle_left")).set_delay(1.6)
			for i in _devils.size():
				var delay := 0.3 + i * 0.45
				b.parallel().tween_property(_flames[i], "modulate:a", 1.0, 0.4).set_delay(delay)
				b.parallel().tween_property(_devils[i], "modulate:a", 1.0, 0.6).set_delay(delay)
				b.parallel().tween_property(_devils[i], "position:y", _devils[i].position.y - 40.0, 0.8).set_delay(delay).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		5:  # El diablo se ríe: todos se acercan un poco.
			b.tween_callback(_look.bind(&"idle_right"))
			b.tween_property(_boss, "position:x", _boss.position.x - 20.0, 1.0)
			for devil in _devils:
				b.parallel().tween_property(devil, "position:x", devil.position.x - 16.0, 1.0)
		6:  # El poncho: el hijo sale de la penumbra y te mira; los demonios se apagan.
			b.tween_callback(_look.bind(&"idle_down"))
			b.tween_property(_hero, "modulate", Color(1, 1, 1, 1), 1.4)
			b.parallel().tween_property(_church, "modulate", PAL.CHURCH_DIM, 1.4)
			b.parallel().tween_property(_boss, "modulate:a", 0.3, 1.4)
			b.parallel().tween_property(_brick, "modulate", Color(PAL.FLAME_LIGHT, 1.0), 1.4)
			for i in _devils.size():
				b.parallel().tween_property(_devils[i], "modulate:a", 0.3, 1.4)
				b.parallel().tween_property(_flames[i], "modulate:a", 0.0, 1.4)
		7:  # "Levántate": mira al ladrillo una última vez.
			b.tween_callback(_look.bind(&"idle_up"))
			b.tween_property(_soul, "scale", Vector2(3, 3), 0.6)


func _look(anim: StringName) -> void:
	_hero.play(anim)


## El texto aparece junto a quien habla (sin salirse de la pantalla).
func _place_text(anchor: Vector2) -> void:
	var point := _cam.get_global_transform() * anchor
	var view := _root.size
	var x := clampf(point.x - TEXT_WIDTH * 0.5, 16.0, maxf(16.0, view.x - TEXT_WIDTH - 16.0))
	var y := clampf(point.y - TEXT_HEIGHT, 16.0, maxf(16.0, view.y - TEXT_HEIGHT - 48.0))
	_text_base = Vector2(x, y)
	_text.position = _text_base


## La voz del diablo tiembla un poco.
func _shake_text() -> void:
	_jitter = create_tween().set_loops()
	_jitter.tween_property(_text, "position", _text_base + Vector2(1, 0), 0.06)
	_jitter.tween_property(_text, "position", _text_base + Vector2(-1, 1), 0.06)
	_jitter.tween_property(_text, "position", _text_base, 0.06)
	_jitter.tween_interval(0.25)


## Un latido rojo en toda la pantalla cuando habla el diablo.
func _red_pulse() -> void:
	var t := create_tween()
	t.tween_property(_flash, "color:a", 0.2, 0.12)
	t.tween_property(_flash, "color:a", 0.0, 0.7)


## Vida de fondo: la cámara respira, el hijo respira, las antorchas y el alma titilan.
## (Tweens en bucle sobre propiedades distintas de las de cada escena: no se pisan.)
func _start_ambience() -> void:
	_drift = create_tween().set_loops()
	_drift.tween_property(_cam, "position", Vector2(6, -3), 3.5).set_trans(Tween.TRANS_SINE)
	_drift.tween_property(_cam, "position", Vector2(-5, 2), 3.5).set_trans(Tween.TRANS_SINE)
	_drift.tween_property(_cam, "position", Vector2.ZERO, 3.0).set_trans(Tween.TRANS_SINE)

	var breath := create_tween().set_loops()
	breath.tween_property(_hero, "offset:y", -0.5, 0.9).set_trans(Tween.TRANS_SINE)
	breath.tween_property(_hero, "offset:y", 0.0, 0.9).set_trans(Tween.TRANS_SINE)

	var glow := create_tween().set_loops()
	glow.tween_property(_soul, "self_modulate:a", 0.55, 1.1).set_trans(Tween.TRANS_SINE)
	glow.tween_property(_soul, "self_modulate:a", 1.0, 1.1).set_trans(Tween.TRANS_SINE)

	for i in _torches.size():
		var flicker := create_tween().set_loops()
		flicker.tween_property(_torches[i], "self_modulate:a", 0.7, 0.18 + i * 0.05)
		flicker.tween_property(_torches[i], "self_modulate:a", 1.0, 0.23 + i * 0.04)


# ---------------------------------------------------------------------------
# ESCENARIO (todo con arte que ya existe en el proyecto)
# ---------------------------------------------------------------------------

func _build() -> void:
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	var back := ColorRect.new()
	back.color = PAL.BLACK
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(back)

	# El escenario queda centrado en la pantalla, sea cual sea su tamaño.
	_stage = Control.new()
	_stage.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_stage)
	_cam = Node2D.new()  # "Cámara": se mueve y se aleja con todo lo de dentro
	_stage.add_child(_cam)

	# Muro de la iglesia con antorchas (fondo del combate, sin el aro rojo del suelo).
	_church = Sprite2D.new()
	_church.texture = TEX_CHURCH
	_church.region_enabled = true
	_church.region_rect = Rect2(0, 0, 640, 240)
	_church.scale = Vector2(2, 2)
	_church.position = Vector2(0, -40)
	_church.modulate = PAL.CHURCH_DIM
	_cam.add_child(_church)

	# Llamas vivas sobre las dos antorchas pintadas del fondo.
	for x: float in [-448.0, 448.0]:
		var torch := _anim_sprite(TEX_FLAME, Vector2(16, 24), _row_frames(0.0, 16.0), 8.0, 2)
		torch.position = Vector2(x, -178)
		_torches.append(torch)

	# El último ladrillo en el muro (mismo color que LastBrick) y el alma del padre.
	_brick = ColorRect.new()
	_brick.color = PAL.BRICK
	_brick.size = Vector2(48, 24)
	_brick.position = Vector2(-24, -166)
	_brick.modulate = Color(PAL.CHURCH_DIM, 0.0)
	_cam.add_child(_brick)
	var mortar := ColorRect.new()  # Borde oscuro de pixel art
	mortar.color = PAL.STONE_DARK
	mortar.position = Vector2(0, 20)
	mortar.size = Vector2(48, 4)
	_brick.add_child(mortar)
	_soul = _anim_sprite(TEX_FLAME, Vector2(16, 24), _row_frames(0.0, 16.0), 6.0, 2)
	_soul.position = Vector2(0, -190)
	_soul.modulate = Color(PAL.VOICE_FATHER, 0.0)

	# Diablo mayor (empieza gris, como en el combate).
	_boss = _anim_sprite(TEX_BOSS, Vector2(64, 64),
			[Vector2(0, 0), Vector2(64, 0), Vector2(0, 64), Vector2(64, 64)], 4.0, 4)
	_boss.position = Vector2(250, 20)
	_boss.modulate = Color(PAL.DEVIL_GRAY, 0.0)

	# Diablitos rojo, azul y verde con su fuego (fila 0 = mirando abajo).
	var xs: Array[float] = [70.0, 200.0, 330.0]
	var textures: Array[Texture2D] = [TEX_RED, TEX_BLUE, TEX_GREEN]
	for i in 3:
		var flame := _anim_sprite(TEX_FLAME, Vector2(16, 24), _row_frames(0.0, 16.0), 8.0, 3)
		flame.position = Vector2(xs[i], 122)
		flame.modulate.a = 0.0
		_flames.append(flame)
		var devil := _anim_sprite(textures[i], Vector2(32, 32), _row_frames(0.0, 32.0), 5.0, 4)
		devil.position = Vector2(xs[i], 112)
		devil.modulate.a = 0.0
		_devils.append(devil)

	# El hijo de Cantuña con el poncho (animaciones Quieto_* del jugador).
	_hero = AnimatedSprite2D.new()
	var frames := SpriteFrames.new()
	frames.remove_animation(&"default")
	_add_anim(frames, &"idle_down", TEX_HERO_IDLE, Vector2(32, 32), _row_frames(0.0, 32.0), 5.0)
	_add_anim(frames, &"idle_up", TEX_HERO_IDLE, Vector2(32, 32), _row_frames(32.0, 32.0), 5.0)
	_add_anim(frames, &"idle_left", TEX_HERO_IDLE, Vector2(32, 32), _row_frames(64.0, 32.0), 5.0)
	_add_anim(frames, &"idle_right", TEX_HERO_IDLE, Vector2(32, 32), _row_frames(96.0, 32.0), 5.0)
	_hero.sprite_frames = frames
	_hero.scale = Vector2(HERO_SCALE, HERO_SCALE)  # Escala entera: pixel art nítido
	_hero.position = Vector2(-170, 90)
	_hero.modulate = PAL.CHURCH_DIM.darkened(0.45)  # Empieza en la penumbra
	_cam.add_child(_hero)
	_hero.play(&"idle_down")

	# Latido rojo del diablo.
	_flash = _full_rect(Color(PAL.DEVIL_RED, 0.0))

	# Voz (estilo del HUD: pixelcraft, contorno negro); se coloca junto a quien habla.
	_text = _label(24)
	_text.size = Vector2(TEXT_WIDTH, TEXT_HEIGHT)
	_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_text.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.visible_characters = 0

	_fade = _full_rect(Color(PAL.BLACK, 1.0))  # Empieza en negro

	# Aviso discreto (encima del fundido).
	var hint := _label(14)
	hint.text = HINT_TEXT
	hint.add_theme_color_override("font_color", PAL.TEXT_DIM)
	hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	hint.offset_left = -440.0
	hint.offset_top = -36.0
	hint.offset_right = -16.0
	hint.offset_bottom = -12.0
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT


func _label(font_size: int) -> Label:
	var label := Label.new()
	label.add_theme_font_override("font", FONT)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", PAL.TEXT)
	label.add_theme_color_override("font_outline_color", PAL.TEXT_OUTLINE)
	label.add_theme_constant_override("outline_size", 4)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(label)
	return label


func _full_rect(color: Color) -> ColorRect:
	var rect := ColorRect.new()
	rect.color = color
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(rect)
	return rect


## 4 cuadros seguidos de una fila de la hoja de sprites.
func _row_frames(y: float, step: float) -> Array:
	return [Vector2(0, y), Vector2(step, y), Vector2(step * 2.0, y), Vector2(step * 3.0, y)]


func _anim_sprite(tex: Texture2D, cell: Vector2, origins: Array, fps: float, sprite_scale: int) -> AnimatedSprite2D:
	var frames := SpriteFrames.new()
	frames.remove_animation(&"default")
	_add_anim(frames, &"loop", tex, cell, origins, fps)
	var sprite := AnimatedSprite2D.new()
	sprite.sprite_frames = frames
	sprite.scale = Vector2(sprite_scale, sprite_scale)  # Escala entera: pixel art nítido
	_cam.add_child(sprite)
	sprite.play(&"loop")
	return sprite


func _add_anim(frames: SpriteFrames, anim: StringName, tex: Texture2D, cell: Vector2, origins: Array, fps: float) -> void:
	frames.add_animation(anim)
	frames.set_animation_speed(anim, fps)
	frames.set_animation_loop(anim, true)
	for origin: Vector2 in origins:
		var atlas := AtlasTexture.new()
		atlas.atlas = tex
		atlas.region = Rect2(origin, cell)
		frames.add_frame(anim, atlas)
