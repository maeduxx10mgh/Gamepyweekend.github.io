## Escena de PRUEBA: recorre el flujo del Nivel 1 / Nivel 3 del documento de diseño.
##   1) Recoge la cerbatana de la mesa  2) Vence al diablito  3) Toma el fuego del cáliz
##   4) Quema los tablones con el dardo de fuego.
## También sirve de EJEMPLO de cómo reaccionar a los eventos del juego.
## Se puede borrar sin afectar a los demás scripts.
extends Node2D

@onready var _devil: Enemy = $Devil


func _ready() -> void:
	# SOLO en la demo: empezamos con el inventario vacío.
	# (En el juego real se llama una vez al empezar una partida NUEVA, no en cada nivel.)
	Inventory.reset()

	# Primera misión (el HUD ya está listo: los hijos se preparan antes que el padre).
	GameEvents.bus().objective_changed.emit("Recoge la cerbatana de la mesa.")

	# La misión va cambiando según lo que pasa en el juego:
	GameEvents.bus().item_added.connect(_on_item_added)
	_devil.defeated.connect(_on_devil_defeated)


func _on_item_added(id: String) -> void:
	match id:  # "match" es como un if/elif más ordenado: compara id con cada opción
		Inventory.CERBATANA:
			GameEvents.bus().objective_changed.emit("Interactúa con el diablito para combatir.")
		Inventory.DARDO_FUEGO:
			GameEvents.bus().objective_changed.emit("Quema los tablones de la derecha con el dardo de fuego.")


func _on_devil_defeated() -> void:
	GameEvents.bus().objective_changed.emit("Toma el fuego del cáliz (arriba al centro).")
