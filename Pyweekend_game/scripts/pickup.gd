## Objeto que el jugador puede RECOGER (cerbatana, cáliz de fuego, agua bendita...).
##
## Es un envoltorio sencillo sobre Interactable: tú eliges QUÉ objeto da (item_id) y
## este script configura el Interactable hijo por ti. Así no hay que tocar sus
## propiedades una por una cada vez que pongas un objeto nuevo en el mapa.
##
## Escena: scenes/pickup.tscn  (Node2D -> Sprite + Interactable con su CollisionShape2D).
## Para usar tu arte: reemplaza el nodo "Sprite" por tu Sprite2D.
class_name Pickup
extends Node2D

## Qué objeto entrega. (Si agregas uno nuevo en Inventory.INFO, agrégalo también aquí.)
@export_enum("cerbatana", "dardo_fuego", "agua_bendita") var item_id: String = "cerbatana"
## Texto que ve el jugador. Si lo dejas vacío usa "Recoger <nombre del objeto>".
@export var prompt: String = ""
## true = el objeto desaparece al recogerlo (cerbatana). false = se queda (cáliz).
@export var remove_on_pickup: bool = true

# "%Interactable" = busca el nodo por su NOMBRE ÚNICO dentro de esta escena.
# Si reorganizas los nodos, el script sigue funcionando.
@onready var _interactable: Interactable = %Interactable


func _ready() -> void:
	_interactable.give_item = item_id        # Al interactuar entrega este objeto
	_interactable.one_shot = true            # Solo se puede recoger una vez
	_interactable.prompt = prompt if prompt != "" else "Recoger " + Inventory.get_display_name(item_id)
	if remove_on_pickup:
		_interactable.node_to_free = self    # Al recogerlo, esta escena entera se elimina

	# Si le agregas tu arte (un Sprite2D o AnimatedSprite2D hijo), el cuadrado amarillo desaparece.
	var placeholder := get_node_or_null("Sprite") as ColorRect
	if placeholder != null:
		for child in get_children():
			if child is Sprite2D or child is AnimatedSprite2D:
				placeholder.hide()
				break
