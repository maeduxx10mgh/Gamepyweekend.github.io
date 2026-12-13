## Enemigo (diablito) con el que se puede combatir.
## Guarda SUS datos (vida, daño); las reglas del combate están en combat_manager.gd.
##
## Escena: scenes/devil.tscn  (StaticBody2D -> colisión + sprite + hijo "Interactable").
## Al interactuar con él (tecla E) se inicia el combate.
##
## Vida medida en GOLPES: hits_to_defeat = 2 significa "muere con 2 dardos".
class_name Enemy
extends StaticBody2D

## Se emite cuando el enemigo es derrotado (justo antes de desaparecer).
signal defeated

@export var enemy_name: String = "Diablito"
@export var hits_to_defeat: int = 2   ## Golpes necesarios para derrotarlo
@export var attack_damage: int = 1    ## Vida que le quita al jugador en cada ataque
@export var player_hp: int = 0        ## Vida del jugador en este combate (0 = la del CombatManager)
## Cada cuántos ataques hace un GOLPE FUERTE (avisado un turno antes). 0 = nunca.
## Ej: 3 = el 3º, 6º, 9º... ataque es fuerte. Cubrirse con el poncho ese turno lo anula.
@export var heavy_every: int = 0
@export var heavy_damage: int = 3     ## Vida que quita el golpe fuerte si no te cubres
## Aspecto y números en el combate ANIMADO (scripts/combat/enemy_catalog.gd): "rojo", "azul", "verde" o "jefe".
@export var catalog_id: String = "rojo"
@export var combat_hp: int = 0   ## Vida en el combate animado (0 = la del catálogo)

var hits_taken: int = 0  # Golpes recibidos hasta ahora

## Opcional: si existe, usa las animaciones "Quieto_*" y "Muerte" (escenas Diablito*.tscn).
@onready var _sprite := get_node_or_null("AnimatedSprite2D") as AnimatedSprite2D

const DEATH_ANIM := &"Muerte"


func _ready() -> void:
	# Reproduce la animación de reposo elegida en la escena (Quieto_down, Quieto_up...).
	if _sprite != null and _sprite.sprite_frames != null and _sprite.animation != DEATH_ANIM:
		_sprite.play()

	# El diablito es sólido: el jugador no lo atraviesa (capa "World").
	collision_layer = 0
	set_collision_layer_value(Player.LAYER_WORLD, true)
	collision_mask = 0

	# Convención: el hijo con la zona de interacción se llama "Interactable".
	var interactable := get_node_or_null("Interactable") as Interactable
	if interactable == null:
		push_warning("Enemy '%s' necesita un hijo llamado 'Interactable'." % name)
		return
	interactable.interacted.connect(_on_interacted)


## Daño que le hace un arma (id de Inventory). Los enemigos con debilidad lo cambian.
func damage_from(_weapon_id: String, base_damage: int) -> int:
	return base_damage


## Datos para el combate animado (vida, ataques, sprites). Los hijos pueden cambiarlo.
func combat_data() -> EnemyData:
	var data := EnemyCatalog.create(catalog_id)
	data.display_name = enemy_name
	if combat_hp > 0:
		data.max_hp = combat_hp
	_fill_combat_look(data)
	data.on_hit = _combat_hit  # Sin bind(data): evita un ciclo de referencias (fuga al salir)
	return data


## Color, debilidad y tinte actuales (los enemigos de color lo sobrescriben).
func _fill_combat_look(_data: EnemyData) -> void:
	pass


## Cada golpe del jugador en el combate animado también cuenta aquí (el jefe cambia de color).
func _combat_hit(data: EnemyData) -> void:
	take_hit(1)
	_fill_combat_look(data)


## Nombre que se muestra durante el combate.
func combat_name() -> String:
	return enemy_name


## Recibe un golpe. mini() evita que hits_taken pase del máximo.
func take_hit(amount: int = 1) -> void:
	hits_taken = mini(hits_taken + amount, hits_to_defeat)


func is_defeated() -> bool:
	return hits_taken >= hits_to_defeat


## Golpes que le faltan para caer.
func hits_left() -> int:
	return hits_to_defeat - hits_taken


## Derrota definitiva: avisa, reproduce "Muerte" (si la hay) y se elimina de la escena.
func defeat() -> void:
	defeated.emit()
	var interactable := get_node_or_null("Interactable") as Interactable
	if interactable != null:
		interactable.enabled = false  # Ya no se puede volver a combatir con él
	if _sprite != null and _sprite.sprite_frames != null and _sprite.sprite_frames.has_animation(DEATH_ANIM):
		_sprite.play(DEATH_ANIM)
		await _sprite.animation_finished
	queue_free()


## Si el jugador pierde el combate, el enemigo se recupera por completo.
func reset() -> void:
	hits_taken = 0


## El Player interactuó con nosotros: pedimos al CombatManager de la escena que empiece el combate.
func _on_interacted(player: Node) -> void:
	# Buscamos el nodo por su GRUPO ("combat_manager"). Lo dejamos sin tipo a propósito:
	# así Enemy y CombatManager no se necesitan mutuamente (evita dependencias circulares).
	var manager := get_tree().get_first_node_in_group("combat_manager")
	if manager == null:
		push_warning("No hay un CombatManager en la escena: arrastra scenes/combat_manager.tscn al nivel.")
		return
	manager.start_combat(self, player)
