## El diablito DORMIDO que cierra la entrada de la iglesia (Nivel 1, tutorial de combate).
##
## Flujo: duerme -> el Player recoge la cerbatana -> interactúa (E) -> despierta ->
## combate de 2 dardos con explicaciones -> al vencerlo se abre la puerta.
## El combate en sí es el de siempre (enemy.gd + combat_manager.gd).
##
## USO: en la sala, pon un diablito (DiablitoRojo.tscn, devil.tscn...) y cambia el script
## de su nodo raíz por este (hits_to_defeat = 2).
## PARA ABRIR LA PUERTA: agrégale un hijo Persistent con
##   flag_on_done = "diablito_dormido_vencido"
## y en la Door pon required_flag con ese mismo texto.
class_name SleepingDevil
extends Enemy

@export var wake_message: String = "¡El diablito despertó!"
@export var locked_message: String = "Necesitas la cerbatana antes de despertarlo."
@export var door_message: String = "¡La puerta de la iglesia se abre!"
## Explicación de cada turno del combate (solo para este diablito).
@export var tutorial_hints: Array[String] = [
	"Pulsa [1] para lanzar un dardo con la cerbatana.",
	"Pulsa [2] para bloquear con el poncho, o [1] para lanzar el segundo dardo.",
	"Pulsa [1]: con el segundo dardo ganas el combate.",
]

## Lo mismo para el combate ANIMADO (se elige con flechas + Enter o con el ratón, no con teclas 1-4).
@export var animated_hints: Array[String] = [
	"Elige Cerbatana: lanza un dardo desde lejos. Usa las flechas y Enter, o el ratón.",
	"Fíjate en la Intención del diablito: te avisa lo que hará. Guardia reduce el golpe.",
	"Sigue con la cerbatana: cada dardo lo debilita. ¡Casi lo tienes!",
]

@export_group("Misiones")
@export var find_weapon_objective: String = "Recoge la cerbatana de la mesa."
@export var fight_objective: String = "Interactúa con el diablito dormido para combatir."

var _sleep_label := Label.new()
var _previous_hints: Array[String] = []
var _previous_animated_hints: Array[String] = []


func _init() -> void:
	combat_hp = 16  # Combate corto de tutorial (unos 2-3 dardos)


func _ready() -> void:
	if combat_hp == 0:
		combat_hp = 16  # _init no corre cuando la escena cambia el script del nodo: se repite aquí
	super()
	if is_queued_for_deletion():
		return  # Persistent: ya fue derrotado en otra visita

	var interactable := get_node_or_null("Interactable") as Interactable
	if interactable != null:
		interactable.prompt = "Despertar al diablito"
		interactable.required_item = Inventory.CERBATANA
		interactable.locked_message = locked_message

	_sleep_label.text = "Zzz"
	_sleep_label.position = Vector2(4, -36)
	add_child(_sleep_label)
	_set_asleep(true)

	defeated.connect(_on_defeated)
	GameEvents.bus().item_added.connect(_on_item_added)
	_show_objective.call_deferred()  # Al final del fotograma: el HUD ya está escuchando


func _show_objective() -> void:
	var has_weapon := Inventory.has_item(Inventory.CERBATANA)
	GameEvents.bus().objective_changed.emit(fight_objective if has_weapon else find_weapon_objective)


func _on_item_added(id: String) -> void:
	if id == Inventory.CERBATANA and not is_defeated():
		_show_objective()


## Despierta y pone las explicaciones en el combate antes de empezarlo.
func _on_interacted(player: Node) -> void:
	var manager = get_tree().get_first_node_in_group("combat_manager")
	if manager != null and manager.state == CombatManager.State.IDLE:
		_set_asleep(false)
		GameEvents.bus().message.emit(wake_message)
		_previous_hints = manager.turn_hints
		manager.turn_hints = tutorial_hints
		_previous_animated_hints = manager.animated_hints
		manager.animated_hints = animated_hints
		manager.combat_finished.connect(_on_combat_finished.bind(manager), CONNECT_ONE_SHOT)
	super(player)


func _on_combat_finished(won: bool, manager: Node) -> void:
	manager.turn_hints = _previous_hints  # Los demás combates no llevan tutorial
	manager.animated_hints = _previous_animated_hints
	if not won:
		_set_asleep(true)


func _on_defeated() -> void:
	GameEvents.bus().objective_changed.emit("")
	GameEvents.bus().message.emit(door_message)


## Dormido = quieto, oscurecido y con "Zzz".
func _set_asleep(asleep: bool) -> void:
	_sleep_label.visible = asleep
	if _sprite == null:
		return
	_sprite.modulate = Color(0.6, 0.6, 0.75) if asleep else Color.WHITE
	if asleep:
		_sprite.pause()
	else:
		_sprite.play()
