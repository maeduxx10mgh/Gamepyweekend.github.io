## Puerta superior MALDITA de la sala central, que lleva a la escalera (Nivel 6).
## Solo se abre usando la botella de agua bendita (se consigue al terminar el ala derecha,
## y para llegar ahí hizo falta el dardo de fuego del ala izquierda: las dos alas completas).
##
## 1ª vez con E (con agua bendita): rompe la maldición.  Siguientes: funciona como Door normal.
## La maldición queda rota para siempre (GameState.MALDICION_ROTA).
##
## Nodo: Node2D con este script. curse_node = sprite/partículas de la maldición (opcional):
## desaparece al purificarla.
class_name CursedDoor
extends Door

@export var curse_node: CanvasItem  ## Efecto visual de la maldición (se desvanece al romperla)
@export var curse_prompt: String = "Usar agua bendita"
@export var curse_message: String = "Una maldición sella la puerta. Completa las dos alas de la iglesia y trae agua bendita."
@export var purify_message: String = "El agua bendita rompe la maldición. La puerta se abre."


func _ready() -> void:
	super()
	if is_purified():
		_remove_curse(false)
	else:
		interactable.prompt = curse_prompt


func is_purified() -> bool:
	return GameState.has_flag(GameState.MALDICION_ROTA)


func _default_color() -> Color:
	return Color(0.2, 0.25, 0.2) if is_purified() else Color(0.4, 0.1, 0.45)  # Morado = maldita


func _on_interacted(player: Node) -> void:
	if is_purified():
		super(player)  # Ya está abierta: cruza como cualquier puerta
		return
	if not Inventory.has_item(Inventory.AGUA_BENDITA):
		AudioManager.door_sound(target_scene, true)  # Maldita: no se abre
		GameEvents.bus().message.emit(curse_message)
		return
	# La botella NO se gasta: el jefe final también se combate con agua bendita.
	GameState.set_flag(GameState.MALDICION_ROTA)
	AudioManager.play_sfx("agua_bendita", 0.0)  # Se rompe la maldición
	GameEvents.bus().message.emit(purify_message)
	_remove_curse(true)


func _remove_curse(animated: bool) -> void:
	interactable.prompt = prompt_text
	queue_redraw()
	if not is_instance_valid(curse_node):
		return
	if animated:
		var tween := create_tween()
		tween.tween_property(curse_node, "modulate:a", 0.0, 0.8)
		tween.tween_callback(curse_node.queue_free)
	else:
		curse_node.queue_free()
