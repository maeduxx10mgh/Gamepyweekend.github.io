## DIABLO MAYOR, jefe final (Nivel 7): aguanta 8 golpes y cambia de color con cada golpe
## recibido: gris -> rojo -> azul -> gris... El arma correcta hace doble daño (ColorDevil).
##
## USO: pon devil.tscn o enemigos.tscn y cambia el script de la raíz por este.
## Agrégale un hijo Persistent con flag_on_done = "jefe_derrotado" (lo necesita LastBrick).
## El color se ve en un aura alrededor y en el nombre durante el combate.
class_name BossDevil
extends ColorDevil

const CYCLE: Array[DevilColor] = [DevilColor.GRIS, DevilColor.ROJO, DevilColor.AZUL]
const AURA := {
	DevilColor.GRIS: Color(0.6, 0.6, 0.6, 0.6),
	DevilColor.ROJO: Color(0.9, 0.15, 0.1, 0.6),
	DevilColor.AZUL: Color(0.15, 0.4, 0.95, 0.6),
}
const COLOR_NAMES := { DevilColor.GRIS: "gris", DevilColor.ROJO: "rojo", DevilColor.AZUL: "azul" }

@export var aura_radius: float = 28.0


# Valores por defecto del jefe (se pueden cambiar en el Inspector).
func _init() -> void:
	enemy_name = "Diablo mayor"
	hits_to_defeat = 8
	player_hp = 5  # Con 3 de vida no se puede ganar: solo daría tiempo a 3 ataques
	color = DevilColor.GRIS


func _ready() -> void:
	super()
	_set_color(DevilColor.GRIS)


func take_hit(amount: int = 1) -> void:
	super(amount)
	_set_color(CYCLE[(CYCLE.find(color) + 1) % CYCLE.size()])
	AudioManager.play_sfx("cambio_jefe", 0.0, -2.0, 0.25)  # gris -> rojo -> azul


func reset() -> void:
	super()
	_set_color(DevilColor.GRIS)


## En el combate animado el jefe usa su propia hoja (Jefe.png) y números.
func _catalog_for_color() -> String:
	return "jefe"


## El arte del jefe solo existe en rojo: gris y azul se consiguen con un tinte.
const TINT := {
	DevilColor.GRIS: Color(0.62, 0.62, 0.68),
	DevilColor.ROJO: Color.WHITE,
	DevilColor.AZUL: Color(0.45, 0.6, 1.5),
}


func _fill_combat_look(data: EnemyData) -> void:
	super(data)
	data.tint = TINT[color]


func combat_name() -> String:
	return "%s (%s)" % [enemy_name, COLOR_NAMES[color]]


func _set_color(new_color: DevilColor) -> void:
	color = new_color
	queue_redraw()


func _draw() -> void:
	draw_circle(Vector2.ZERO, aura_radius, AURA[color])
