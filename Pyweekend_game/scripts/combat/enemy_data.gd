## Datos de un enemigo de combate. Es un Resource: puedes crear uno por enemigo
## (clic derecho en FileSystem > Nuevo recurso > EnemyData) y editarlo en el inspector.
## Si no creas ninguno, EnemyData.new() ya viene configurado como el Diablito Rojo.
## Los enemigos del juego están armados en enemy_catalog.gd (rojo, azul, verde y jefe).
class_name EnemyData
extends Resource

## Tipos de daño. Cada enemigo puede ser débil o resistente a cada uno.
enum Element { FISICO, FUEGO, SAGRADO }

@export var display_name: String = "Diablito"
@export var max_hp: int = 40

@export_group("Imagen en combate")
## Hoja de sprites del enemigo. Vacío = usa DiablitoRojo.png.
@export var sprite_sheet: Texture2D
@export var frame_size: Vector2i = Vector2i(32, 32)   ## Tamaño de cada cuadro de la hoja
## Cuadros como (columna, fila). Si dejas vacío windup/strike/hurt, se usan cuadros del reposo.
## En las hojas de los diablitos: fila 1 = mirando a la izquierda (hacia el jugador), fila 3 = muerte.
@export var idle_cells: Array[Vector2i] = []
@export var windup_cells: Array[Vector2i] = []   ## Se prepara / carga el ataque
@export var strike_cells: Array[Vector2i] = []   ## Golpea
@export var hurt_cells: Array[Vector2i] = []     ## Recibe daño
@export var death_cells: Array[Vector2i] = []    ## Animación de muerte (opcional)
@export var idle_fps: float = 5.0
@export var sprite_scale: float = 1.0            ## Multiplica su tamaño en pantalla (jefe de 64 px: 0.6)

@export_group("Ataques")
@export var attack_min: int = 4    ## Zarpazo
@export var attack_max: int = 7
@export var charge_min: int = 10   ## Embestida (se anuncia un turno antes)
@export var charge_max: int = 14

@export_group("Multiplicadores de daño (1 = normal, 2 = débil, 0.5 = resiste)")
@export var physical_multiplier: float = 1.0
@export var fire_multiplier: float = 1.0
@export var holy_multiplier: float = 2.0  ## Los diablitos odian el agua bendita


## Se rellenan EN EL COMBATE desde el Enemy (ver Enemy.combat_data) y pueden cambiar a mitad de combate.
var weakness_action: String = ""       ## Id de la acción que le hace doble daño ("cerbatana", "dardo_fuego", "agua_bendita")
var color_name: String = ""            ## Si no está vacío, se muestra en el estado: [Color: rojo]
var tint: Color = Color.WHITE          ## Tinte del sprite (el jefe solo tiene arte rojo)
var on_hit: Callable = Callable()      ## Se llama tras cada golpe del jugador (el jefe cambia de color)
const WEAKNESS_MULT := 2.0


func get_multiplier(element: int) -> float:
	match element:
		Element.FUEGO:
			return fire_multiplier
		Element.SAGRADO:
			return holy_multiplier
		_:
			return physical_multiplier
