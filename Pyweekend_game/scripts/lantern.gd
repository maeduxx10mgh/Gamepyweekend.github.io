## Linterna que se enciende con E (Nivel 4, sala oscura del ala derecha).
## Al encenderse ilumina su zona con una luz 2D y avisa a DarkRoom, que aclara la sala.
## Una vez encendida, sigue encendida al volver (Nivel 5: "la sala oscura ya iluminada").
##
## Nodo: Node2D con este script. Si no tiene un hijo PointLight2D llamado "Light", lo crea.
## Arte opcional: dos hijos Sprite2D llamados "SpriteOff" (apagada) y "SpriteOn" (encendida);
## el script muestra el que corresponda.
## La sala necesita un nodo CanvasModulate con dark_room.gd para verse oscura.
class_name Lantern
extends WorldObject

## Se emite al encenderse (también al cargar una linterna que ya estaba encendida).
signal lit

@export var light_radius: float = 160.0               ## Alcance de la luz en px
@export var light_color: Color = Color(1.0, 0.8, 0.5)  ## Luz cálida de vela
@export var light_energy: float = 1.2
@export var start_lit: bool = false                    ## true = empieza encendida
@export var prompt: String = "Encender linterna"
@export var lit_message: String = "La linterna ilumina la sala."

const LIGHT_TEXTURE_SIZE := 256

var _lit := false
var _light: PointLight2D
var _sprite_off: CanvasItem
var _sprite_on: CanvasItem


func _ready() -> void:
	super()
	add_to_group("lanterns")
	interactable.prompt = prompt
	interactable.one_shot = true

	_light = get_node_or_null("Light") as PointLight2D
	if _light == null:
		_light = PointLight2D.new()
		_light.name = "Light"
		_light.texture = _make_light_texture()
		add_child(_light)
	if _light.texture != null:
		_light.texture_scale = light_radius * 2.0 / _light.texture.get_width()
	_light.color = light_color
	_light.energy = light_energy
	_light.enabled = false
	_sprite_off = get_node_or_null("SpriteOff") as CanvasItem
	_sprite_on = get_node_or_null("SpriteOn") as CanvasItem
	_refresh_sprites()

	if start_lit or GameState.has_flag(GameState.key_for(self)):
		_turn_on(false)


func is_lit() -> bool:
	return _lit


func _default_color() -> Color:
	return Color(1.0, 0.85, 0.3) if _lit else Color(0.35, 0.3, 0.2)


func _on_interacted(_player: Node) -> void:
	GameState.set_flag(GameState.key_for(self))
	GameEvents.bus().message.emit(lit_message)
	_turn_on(true)


func _turn_on(animated: bool) -> void:
	if _lit:
		return
	_lit = true
	interactable.enabled = false
	_light.enabled = true
	if animated:  # La luz "prende" poco a poco
		_light.energy = 0.0
		create_tween().tween_property(_light, "energy", light_energy, 0.5)
	queue_redraw()
	_refresh_sprites()
	lit.emit()


func _refresh_sprites() -> void:
	if is_instance_valid(_sprite_off):
		_sprite_off.visible = not _lit
	if is_instance_valid(_sprite_on):
		_sprite_on.visible = _lit


## Círculo blanco que se desvanece hacia el borde (luz por defecto, sin arte).
func _make_light_texture() -> GradientTexture2D:
	var gradient := Gradient.new()
	gradient.set_color(0, Color.WHITE)
	gradient.set_color(1, Color(1, 1, 1, 0))
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	texture.width = LIGHT_TEXTURE_SIZE
	texture.height = LIGHT_TEXTURE_SIZE
	return texture
